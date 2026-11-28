import XCTest
@testable import PomodoroCore

final class TimerEngineTests: XCTestCase {
    let t0 = Date(timeIntervalSince1970: 1_800_000_000)
    var settings = PomodoroSettings(focusMinutes: 25, shortBreakMinutes: 5, longBreakMinutes: 15,
                                    longBreakInterval: 4, dailyTarget: 8)

    func makeEngine() -> TimerEngine {
        TimerEngine(settings: settings, now: t0, calendar: utcCalendar)
    }

    var utcCalendar: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        return c
    }

    func testPlannedDay() {
        // 25分×8回、休憩は 5,5,5,15,5,5,5（8回目の後は含めない）
        let plan = settings.plannedDay
        XCTAssertEqual(plan.focus, 8 * 25 * 60)
        XCTAssertEqual(plan.breaks, (6 * 5 + 15) * 60)
    }

    func testSecondsUntilDisplayChange() {
        XCTAssertEqual(TimerEngine.secondsUntilDisplayChange(remaining: 299.3, step: 1), 0.3, accuracy: 1e-9)
        // ちょうど整数のときは、次に変わるのは1秒後
        XCTAssertEqual(TimerEngine.secondsUntilDisplayChange(remaining: 299, step: 1), 1, accuracy: 1e-9)
        XCTAssertEqual(TimerEngine.secondsUntilDisplayChange(remaining: 125, step: 60), 5, accuracy: 1e-9)
        XCTAssertEqual(TimerEngine.secondsUntilDisplayChange(remaining: 0, step: 1), 0)
    }

    func testCompletedCountResetsOnNewDay() {
        var e = makeEngine()
        e.startFocus(task: nil, now: t0)
        _ = e.tick(now: t0.addingTimeInterval(25 * 60))
        e.skipBreak(now: t0.addingTimeInterval(26 * 60))
        XCTAssertEqual(e.completedCount(asOf: t0.addingTimeInterval(27 * 60)), 1)
        XCTAssertEqual(e.completedCount(asOf: t0.addingTimeInterval(24 * 3600)), 0)
    }

    func testAutoStartFocusAfterBreak() {
        settings.autoStartFocus = true
        var e = makeEngine()
        e.startFocus(task: "A", now: t0)
        _ = e.tick(now: t0.addingTimeInterval(25 * 60))
        let breakEnd = t0.addingTimeInterval(30 * 60)
        XCTAssertEqual(e.tick(now: breakEnd), [.breakEnded, .focusAutoStarted])
        XCTAssertEqual(e.state.phase, .focus)
        XCTAssertEqual(e.state.currentTask, "A")
        XCTAssertEqual(e.state.endsAt, breakEnd.addingTimeInterval(25 * 60))
    }

    func testAutoStartSkippedWhenAwayOrGoalReached() {
        settings.autoStartFocus = true
        var e = makeEngine()
        e.startFocus(task: nil, now: t0)
        _ = e.tick(now: t0.addingTimeInterval(25 * 60))
        // スリープ明けで休憩の終わりから10分経っている
        _ = e.tick(now: t0.addingTimeInterval(40 * 60))
        XCTAssertEqual(e.state.phase, .awaitingFocus)

        settings.dailyTarget = 1
        var reached = makeEngine()
        reached.startFocus(task: nil, now: t0)
        _ = reached.tick(now: t0.addingTimeInterval(25 * 60))
        _ = reached.tick(now: t0.addingTimeInterval(30 * 60))
        XCTAssertEqual(reached.state.phase, .awaitingFocus)
    }

    func testOldSettingsStillDecode() throws {
        let old = #"{"focusMinutes":50,"shortBreakMinutes":10,"longBreakMinutes":20,"longBreakInterval":3,"dailyTarget":6}"#
        let decoded = try JSONDecoder().decode(PomodoroSettings.self, from: Data(old.utf8))
        XCTAssertEqual(decoded.focusMinutes, 50)
        XCTAssertFalse(decoded.autoStartFocus)
    }

    func testStartsIdle() {
        let e = makeEngine()
        XCTAssertEqual(e.state.phase, .idle)
        XCTAssertEqual(e.state.completedToday, 0)
    }

    func testStartFocusSetsEndsAtAndTask() {
        var e = makeEngine()
        e.startFocus(task: "資料作成", now: t0)
        XCTAssertEqual(e.state.phase, .focus)
        XCTAssertEqual(e.state.endsAt, t0.addingTimeInterval(25 * 60))
        XCTAssertEqual(e.state.currentTask, "資料作成")
        XCTAssertEqual(e.remaining(now: t0.addingTimeInterval(60)), 24 * 60)
    }

    func testEmptyTaskIsNil() {
        var e = makeEngine()
        e.startFocus(task: "  ", now: t0)
        XCTAssertNil(e.state.currentTask)
    }

    func testTickBeforeEndDoesNothing() {
        var e = makeEngine()
        e.startFocus(task: nil, now: t0)
        XCTAssertEqual(e.tick(now: t0.addingTimeInterval(100)), [])
        XCTAssertEqual(e.state.phase, .focus)
    }

    func testFocusEndGoesToShortBreakAndCounts() {
        var e = makeEngine()
        e.startFocus(task: "A", now: t0)
        let end = t0.addingTimeInterval(25 * 60)
        let events = e.tick(now: end)
        XCTAssertEqual(e.state.phase, .shortBreak)
        XCTAssertEqual(e.state.completedToday, 1)
        XCTAssertEqual(e.state.endsAt, end.addingTimeInterval(5 * 60))
        XCTAssertEqual(events, [.focusCompleted(task: "A", startedAt: t0, endedAt: end), .breakStarted(.shortBreak)])
    }

    func testTargetReachedEvent() {
        settings.dailyTarget = 1
        var e = makeEngine()
        e.startFocus(task: nil, now: t0)
        XCTAssertTrue(e.tick(now: t0.addingTimeInterval(25 * 60)).contains(.targetReached))
    }

    func testLongBreakEveryInterval() {
        var e = makeEngine()
        var now = t0
        for i in 1...4 {
            e.startFocus(task: nil, now: now)
            now = now.addingTimeInterval(25 * 60)
            _ = e.tick(now: now)
            XCTAssertEqual(e.state.phase, i == 4 ? .longBreak : .shortBreak, "cycle \(i)")
            e.skipBreak(now: now)
        }
        XCTAssertEqual(e.state.endsAt, nil)
    }

    func testBreakEndGoesToAwaitingFocus() {
        var e = makeEngine()
        e.startFocus(task: nil, now: t0)
        _ = e.tick(now: t0.addingTimeInterval(25 * 60))
        let events = e.tick(now: t0.addingTimeInterval(30 * 60))
        XCTAssertEqual(e.state.phase, .awaitingFocus)
        XCTAssertEqual(events, [.breakEnded])
        XCTAssertNil(e.state.endsAt)
    }

    func testSkipBreakGoesToAwaitingFocus() {
        var e = makeEngine()
        e.startFocus(task: nil, now: t0)
        _ = e.tick(now: t0.addingTimeInterval(25 * 60))
        e.skipBreak(now: t0.addingTimeInterval(26 * 60))
        XCTAssertEqual(e.state.phase, .awaitingFocus)
    }

    func testSleepThroughFocusStartsBreakFromWakeTime() {
        var e = makeEngine()
        e.startFocus(task: nil, now: t0)
        let wake = t0.addingTimeInterval(3 * 3600)
        _ = e.tick(now: wake)
        XCTAssertEqual(e.state.phase, .shortBreak)
        XCTAssertEqual(e.state.endsAt, wake.addingTimeInterval(5 * 60))
    }

    func testPauseAndResume() {
        var e = makeEngine()
        e.startFocus(task: nil, now: t0)
        e.pause(now: t0.addingTimeInterval(60))
        XCTAssertTrue(e.state.isPaused)
        XCTAssertEqual(e.remaining(now: t0.addingTimeInterval(600)), 24 * 60)
        XCTAssertEqual(e.tick(now: t0.addingTimeInterval(3600)), [])
        e.resume(now: t0.addingTimeInterval(600))
        XCTAssertFalse(e.state.isPaused)
        XCTAssertEqual(e.state.endsAt, t0.addingTimeInterval(600 + 24 * 60))
    }

    func testAbortFocusDoesNotCount() {
        var e = makeEngine()
        e.startFocus(task: nil, now: t0)
        e.abortFocus()
        XCTAssertEqual(e.state.phase, .idle)
        XCTAssertEqual(e.state.completedToday, 0)
    }

    func testEndDayAndResetDay() {
        var e = makeEngine()
        e.startFocus(task: nil, now: t0)
        _ = e.tick(now: t0.addingTimeInterval(25 * 60))
        e.endDay()
        XCTAssertEqual(e.state.phase, .dayEnded)
        XCTAssertEqual(e.state.completedToday, 1)
        e.resetDay(now: t0.addingTimeInterval(3600))
        XCTAssertEqual(e.state.phase, .idle)
        XCTAssertEqual(e.state.completedToday, 0)
    }

    func testTargetReached() {
        settings.dailyTarget = 1
        var e = makeEngine()
        e.startFocus(task: nil, now: t0)
        XCTAssertFalse(e.isTargetReached)
        _ = e.tick(now: t0.addingTimeInterval(25 * 60))
        XCTAssertTrue(e.isTargetReached)
        XCTAssertEqual(e.extraSessions, 0)
        // 目標到達後も続行できる
        e.skipBreak(now: t0.addingTimeInterval(26 * 60))
        e.startFocus(task: nil, now: t0.addingTimeInterval(26 * 60))
        XCTAssertEqual(e.state.phase, .focus)
        XCTAssertEqual(e.extraSessions, 1)
        // 目標超過分では targetReached は出ない
        let events = e.tick(now: t0.addingTimeInterval(51 * 60))
        XCTAssertFalse(events.contains(.targetReached))
    }

    func testDayRolloverResetsCountWhenNotRunning() {
        var e = makeEngine()
        e.startFocus(task: nil, now: t0)
        _ = e.tick(now: t0.addingTimeInterval(25 * 60))
        e.skipBreak(now: t0.addingTimeInterval(26 * 60))
        let nextDay = t0.addingTimeInterval(24 * 3600)
        _ = e.tick(now: nextDay)
        XCTAssertEqual(e.state.completedToday, 0)
        XCTAssertEqual(e.state.phase, .idle)
    }

    func testDayRolloverWaitsWhileFocusRunning() {
        var e = makeEngine()
        e.startFocus(task: nil, now: t0)
        _ = e.tick(now: t0.addingTimeInterval(25 * 60))
        e.skipBreak(now: t0.addingTimeInterval(25 * 60))
        let lateNight = utcCalendar.startOfDay(for: t0).addingTimeInterval(24 * 3600 - 60)
        e.startFocus(task: nil, now: lateNight)
        _ = e.tick(now: lateNight.addingTimeInterval(120))
        XCTAssertEqual(e.state.phase, .focus)
        XCTAssertEqual(e.state.completedToday, 1)
    }

    func testMeetingDuringFocusDiscardsFocus() {
        var e = makeEngine()
        e.startFocus(task: "A", now: t0)
        e.startMeeting(minutes: nil, now: t0.addingTimeInterval(600))
        XCTAssertEqual(e.state.phase, .meeting)
        XCTAssertNil(e.state.endsAt)
        // 手動 MTG は時間が経っても終わらない
        XCTAssertEqual(e.tick(now: t0.addingTimeInterval(5 * 3600)), [])
        XCTAssertEqual(e.state.completedToday, 0)
        e.endMeeting()
        XCTAssertEqual(e.state.phase, .awaitingFocus)
        XCTAssertEqual(e.state.currentTask, "A")
    }

    func testTimedMeetingEndsAutomatically() {
        var e = makeEngine()
        e.startMeeting(minutes: 30, now: t0)
        XCTAssertEqual(e.remaining(now: t0.addingTimeInterval(60)), 29 * 60)
        XCTAssertEqual(e.tick(now: t0.addingTimeInterval(30 * 60)), [.meetingEnded])
        XCTAssertEqual(e.state.phase, .awaitingFocus)
    }

    func testMeetingDuringBreakStopsBreak() {
        var e = makeEngine()
        e.startFocus(task: nil, now: t0)
        _ = e.tick(now: t0.addingTimeInterval(25 * 60))
        e.startMeeting(minutes: nil, now: t0.addingTimeInterval(26 * 60))
        XCTAssertEqual(e.state.phase, .meeting)
        XCTAssertEqual(e.state.completedToday, 1)
    }

    func testStateIsCodable() throws {
        var e = makeEngine()
        e.startFocus(task: "X", now: t0)
        let data = try JSONEncoder().encode(e.state)
        let decoded = try JSONDecoder().decode(TimerState.self, from: data)
        XCTAssertEqual(decoded, e.state)
    }
}

final class SessionLogTests: XCTestCase {
    func testRecentTasksDedupAndOrder() {
        var log = SessionLog()
        log.remember(task: "A")
        log.remember(task: "B")
        log.remember(task: " A ")
        XCTAssertEqual(log.recentTasks, ["A", "B"])
    }

    func testSuggestionsFilter() {
        var log = SessionLog()
        ["見積書", "メール返信", "見積の確認"].forEach { log.remember(task: $0) }
        XCTAssertEqual(log.suggestions(for: "見積"), ["見積の確認", "見積書"])
        XCTAssertEqual(log.suggestions(for: "").count, 3)
    }
}
