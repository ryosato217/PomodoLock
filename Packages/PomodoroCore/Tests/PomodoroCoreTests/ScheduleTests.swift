import XCTest
@testable import PomodoroCore

final class ScheduleTests: XCTestCase {
    // 2027-01-15 08:00 UTC
    let t0 = Date(timeIntervalSince1970: 1_800_000_000)
    var settings = PomodoroSettings(focusMinutes: 25, shortBreakMinutes: 5, longBreakMinutes: 15,
                                    longBreakInterval: 4, dailyTarget: 8)

    var calendar: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        return c
    }

    func makeEngine() -> TimerEngine { TimerEngine(settings: settings, now: t0, calendar: calendar) }
    func at(_ minutes: Double) -> Date { t0.addingTimeInterval(minutes * 60) }

    // MARK: - MTG の予定

    func testAddMeetingValidates() {
        var e = makeEngine()
        XCTAssertThrowsError(try e.addMeeting(start: at(60), end: at(60), title: nil, now: t0)) {
            XCTAssertEqual($0 as? ScheduleError, .endNotAfterStart)
        }
        XCTAssertThrowsError(try e.addMeeting(start: at(-60), end: at(-30), title: nil, now: t0)) {
            XCTAssertEqual($0 as? ScheduleError, .alreadyOver)
        }
    }

    func testMeetingsAreSortedAndTitleTrimmed() throws {
        var e = makeEngine()
        try e.addMeeting(start: at(120), end: at(150), title: "  定例 ", now: t0)
        try e.addMeeting(start: at(60), end: at(90), title: "  ", now: t0)
        XCTAssertEqual(e.state.meetings.map(\.title), [nil, "定例"])
    }

    func testScheduledMeetingInterruptsFocus() throws {
        var e = makeEngine()
        let block = try e.addMeeting(start: at(10), end: at(70), title: "定例", now: t0)
        e.startFocus(task: "A", now: t0)
        XCTAssertEqual(e.tick(now: at(10)), [.meetingStarted(block, interruptedFocus: true)])
        XCTAssertEqual(e.state.phase, .meeting)
        XCTAssertEqual(e.state.endsAt, at(70))
        XCTAssertEqual(e.state.completedToday, 0)
        XCTAssertEqual(e.tick(now: at(70)), [.meetingEnded])
        XCTAssertEqual(e.state.phase, .awaitingFocus)
    }

    func testScheduledMeetingReleasesBreakLockEvenWhenPaused() throws {
        var e = makeEngine()
        e.startFocus(task: nil, now: t0)
        _ = e.tick(now: at(25))
        e.pause(now: at(26))
        let block = try e.addMeeting(start: at(27), end: at(60), title: nil, now: at(26))
        XCTAssertEqual(e.tick(now: at(27)), [.meetingStarted(block, interruptedFocus: false)])
        XCTAssertEqual(e.state.phase, .meeting)
        XCTAssertFalse(e.state.isPaused)
    }

    func testMeetingEndedEarlyIsNotReentered() throws {
        var e = makeEngine()
        try e.addMeeting(start: at(0), end: at(60), title: nil, now: t0)
        _ = e.tick(now: at(1))
        e.endMeeting()
        XCTAssertEqual(e.tick(now: at(2)), [])
        XCTAssertEqual(e.state.phase, .awaitingFocus)
    }

    func testRemovingCurrentMeetingEndsIt() throws {
        var e = makeEngine()
        let block = try e.addMeeting(start: at(0), end: at(60), title: nil, now: t0)
        _ = e.tick(now: at(1))
        XCTAssertTrue(e.removeMeeting(id: block.id, now: at(2)))
        XCTAssertEqual(e.state.phase, .awaitingFocus)
        XCTAssertTrue(e.state.meetings.isEmpty)
    }

    func testMeetingsClearOnNewDay() throws {
        var e = makeEngine()
        try e.addMeeting(start: at(60), end: at(90), title: nil, now: t0)
        e.setWorkdayEnd(at(600), now: t0)
        e.setTargetOverride(3, now: t0)
        _ = e.tick(now: t0.addingTimeInterval(24 * 3600))
        XCTAssertTrue(e.state.meetings.isEmpty)
        XCTAssertNil(e.state.workdayEnd)
        XCTAssertNil(e.state.targetOverride)
    }

    // MARK: - 終業時刻

    func testWorkdayEndEndsDayWhenIdleOrOnBreak() {
        var e = makeEngine()
        e.setWorkdayEnd(at(30), now: t0)
        e.startFocus(task: nil, now: t0)
        _ = e.tick(now: at(25))
        XCTAssertEqual(e.state.phase, .shortBreak)
        XCTAssertEqual(e.tick(now: at(30)), [.workdayEnded])
        XCTAssertEqual(e.state.phase, .dayEnded)
    }

    func testFocusRunningPastWorkdayEndFinishesThenEnds() {
        var e = makeEngine()
        e.setWorkdayEnd(at(10), now: t0)
        e.startFocus(task: nil, now: t0)
        XCTAssertEqual(e.tick(now: at(10)), [])
        let events = e.tick(now: at(25))
        XCTAssertTrue(events.contains(.workdayEnded))
        XCTAssertEqual(e.state.completedToday, 1)
        XCTAssertEqual(e.state.phase, .dayEnded)
    }

    // MARK: - 今日だけの目標

    func testTargetOverride() {
        var e = makeEngine()
        e.setTargetOverride(1, now: t0)
        XCTAssertEqual(e.dailyTarget, 1)
        e.startFocus(task: nil, now: t0)
        XCTAssertTrue(e.tick(now: at(25)).contains(.targetReached))
        e.setTargetOverride(nil, now: at(26))
        XCTAssertEqual(e.dailyTarget, 8)
    }

    func testTargetIsClampedEvenWhenStoredOutOfRange() {
        var e = makeEngine()
        e.setTargetOverride(1_000_000_000_000, now: t0)
        XCTAssertEqual(e.dailyTarget, 30)
        // 以前のバージョンで保存された範囲外の値も丸める
        e.state.targetOverride = Int.max
        XCTAssertEqual(e.dailyTarget, 30)
        XCTAssertEqual(e.projection(now: t0, limit: e.dailyTarget).sessions, 30)
    }

    func testSecondsUntilBreak() {
        var e = makeEngine()
        XCTAssertNil(e.secondsUntilBreak(now: t0))
        e.startFocus(task: nil, now: t0)
        XCTAssertEqual(e.secondsUntilBreak(now: at(24.5)), 30)
        e.pause(now: at(24.5))
        XCTAssertNil(e.secondsUntilBreak(now: at(24.5)))
        e.resume(now: at(30))
        XCTAssertEqual(e.secondsUntilBreak(now: at(30)), 30)
        // 終業時刻を過ぎて終わる作業の後は休憩に入らない
        e.setWorkdayEnd(at(30.25), now: at(30))
        XCTAssertNil(e.secondsUntilBreak(now: at(30)))
    }

    func testTimelineStopsAtHundredEvenForHugeLimit() {
        let e = makeEngine()
        XCTAssertEqual(e.projection(now: t0, limit: Int.max).sessions, 100)
    }

    func testMeetingMinutesAreClamped() {
        var e = makeEngine()
        e.startMeeting(minutes: Int.max, now: t0)
        XCTAssertEqual(e.state.endsAt, at(24 * 60))
    }

    // MARK: - 作業開始時の衝突

    func testFocusConflict() throws {
        var e = makeEngine()
        XCTAssertNil(e.focusConflict(now: t0))
        let block = try e.addMeeting(start: at(18), end: at(60), title: nil, now: t0)
        XCTAssertEqual(e.focusConflict(now: t0), .meeting(block, available: 18 * 60))
        XCTAssertNil(e.focusConflict(now: at(60)))
        e.setWorkdayEnd(at(80), now: t0)
        XCTAssertEqual(e.focusConflict(now: at(60)), .workdayEnd(at(80), available: 20 * 60))
    }

    func testAutoStartSkippedWhenNextFocusConflicts() throws {
        settings.autoStartFocus = true
        var e = makeEngine()
        e.startFocus(task: nil, now: t0)
        _ = e.tick(now: at(25))
        try e.addMeeting(start: at(40), end: at(60), title: nil, now: at(25))
        _ = e.tick(now: at(30))
        XCTAssertEqual(e.state.phase, .awaitingFocus)
    }

    func testNextScheduledTime() throws {
        var e = makeEngine()
        XCTAssertNil(e.nextScheduledTime(after: t0))
        e.setWorkdayEnd(at(300), now: t0)
        try e.addMeeting(start: at(60), end: at(90), title: nil, now: t0)
        XCTAssertEqual(e.nextScheduledTime(after: t0), at(60))
        _ = e.tick(now: at(60))
        XCTAssertEqual(e.nextScheduledTime(after: at(61)), at(300))
    }

    // MARK: - 見通し

    func testProjectionWithoutSchedule() {
        let e = makeEngine()
        let p = e.projection(now: t0, limit: 8)
        let plan = settings.plannedDay
        XCTAssertEqual(p.sessions, 8)
        XCTAssertEqual(p.finish, t0.addingTimeInterval(plan.focus + plan.breaks))
        XCTAssertTrue(p.reachesLimit)
    }

    func testProjectionSkipsMeetingAndStopsAtWorkdayEnd() throws {
        var e = makeEngine()
        // 作業 0-25、休憩 25-30、MTG 40-100（30 から始めると収まらない）→ 100-125、休憩、130-155
        try e.addMeeting(start: at(40), end: at(100), title: nil, now: t0)
        let p = e.projection(now: t0, limit: 3)
        XCTAssertEqual(p.finish, at(155))
        e.setWorkdayEnd(at(150), now: t0)
        let capped = e.projection(now: t0, limit: nil)
        XCTAssertEqual(capped.sessions, 2)
        XCTAssertEqual(capped.finish, at(125))
    }

    func testProjectionCountsRunningFocus() {
        var e = makeEngine()
        e.startFocus(task: nil, now: t0)
        let p = e.projection(now: at(10), limit: 1)
        XCTAssertEqual(p.sessions, 1)
        XCTAssertEqual(p.finish, at(25))
    }

    func testOldStateStillDecodes() throws {
        let old = #"{"phase":"idle","completedToday":2,"day":"2027-01-15"}"#
        let state = try JSONDecoder().decode(TimerState.self, from: Data(old.utf8))
        XCTAssertEqual(state.completedToday, 2)
        XCTAssertTrue(state.meetings.isEmpty)
    }
}

final class TimelineTests: XCTestCase {
    let t0 = Date(timeIntervalSince1970: 1_800_000_000)
    func at(_ minutes: Double) -> Date { t0.addingTimeInterval(minutes * 60) }

    func testTimelineInterleavesMeeting() throws {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        var e = TimerEngine(settings: PomodoroSettings(), now: t0, calendar: c)
        try e.addMeeting(start: at(40), end: at(100), title: "定例", now: t0)
        let items = e.timeline(now: t0, limit: 2)
        XCTAssertEqual(items.map(\.kind), [.focus, .rest, .meeting, .focus])
        XCTAssertEqual(items[2], PlanItem(kind: .meeting, start: at(40), end: at(100), title: "定例"))
        XCTAssertEqual(items[3].start, at(100))
    }
}
