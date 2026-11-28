import Foundation

public struct PomodoroSettings: Codable, Equatable, Sendable {
    public var focusMinutes: Int
    public var shortBreakMinutes: Int
    public var longBreakMinutes: Int
    /// 何回の作業ごとに long break を取るか
    public var longBreakInterval: Int
    public var dailyTarget: Int
    /// 休憩が終わったら、確認を挟まずに次の作業を始める
    public var autoStartFocus: Bool

    /// 1日の目標回数として扱う範囲（設定画面・CLI・AI 連携で共通）
    public static let dailyTargetRange = 1...30
    /// MTG モードの長さとして扱う範囲（分）
    public static let meetingMinutesRange = 1...(24 * 60)

    public init(focusMinutes: Int = 25, shortBreakMinutes: Int = 5, longBreakMinutes: Int = 15,
                longBreakInterval: Int = 4, dailyTarget: Int = 8, autoStartFocus: Bool = false) {
        self.focusMinutes = focusMinutes
        self.shortBreakMinutes = shortBreakMinutes
        self.longBreakMinutes = longBreakMinutes
        self.longBreakInterval = longBreakInterval
        self.dailyTarget = dailyTarget
        self.autoStartFocus = autoStartFocus
    }

    /// 項目を足しても、以前に保存した設定を読めるように（無い項目は既定値）
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = PomodoroSettings()
        focusMinutes = try c.decodeIfPresent(Int.self, forKey: .focusMinutes) ?? d.focusMinutes
        shortBreakMinutes = try c.decodeIfPresent(Int.self, forKey: .shortBreakMinutes) ?? d.shortBreakMinutes
        longBreakMinutes = try c.decodeIfPresent(Int.self, forKey: .longBreakMinutes) ?? d.longBreakMinutes
        longBreakInterval = try c.decodeIfPresent(Int.self, forKey: .longBreakInterval) ?? d.longBreakInterval
        dailyTarget = try c.decodeIfPresent(Int.self, forKey: .dailyTarget) ?? d.dailyTarget
        autoStartFocus = try c.decodeIfPresent(Bool.self, forKey: .autoStartFocus) ?? d.autoStartFocus
    }

    /// 目標回数をこなすのにかかる時間。最後の作業の後の休憩は含めない
    public var plannedDay: (focus: TimeInterval, breaks: TimeInterval) {
        (duration(of: .focus) * Double(dailyTarget), breakTime(afterSessions: 1..<max(1, dailyTarget)))
    }

    /// 指定した回（1始まり）の作業の後に取る休憩の合計
    private func breakTime(afterSessions sessions: Range<Int>) -> TimeInterval {
        sessions.reduce(0.0) { $0 + breakDuration(afterSession: $1) }
    }

    /// n 回目（1始まり）の作業の後に取る休憩の長さ
    public func breakDuration(afterSession n: Int) -> TimeInterval {
        duration(of: n % max(1, longBreakInterval) == 0 ? .longBreak : .shortBreak)
    }

    public func duration(of phase: Phase) -> TimeInterval {
        switch phase {
        case .focus: TimeInterval(focusMinutes * 60)
        case .shortBreak: TimeInterval(shortBreakMinutes * 60)
        case .longBreak: TimeInterval(longBreakMinutes * 60)
        default: 0
        }
    }
}

public enum Phase: String, Codable, Sendable {
    case idle, focus, shortBreak, longBreak, awaitingFocus, dayEnded
    /// MTG 中。タイマーも休憩画面も止める。endsAt が nil なら手動で終了するまで
    case meeting

    public var isBreak: Bool { self == .shortBreak || self == .longBreak }
    public var isRunning: Bool { self == .focus || isBreak }
}

public struct TimerState: Codable, Equatable, Sendable {
    public var phase: Phase = .idle
    /// 実行中フェーズの終了時刻。残り時間は常にここから計算する（スリープに強い）
    public var endsAt: Date?
    public var pausedRemaining: TimeInterval?
    public var focusStartedAt: Date?
    public var currentTask: String?
    public var completedToday: Int = 0
    /// completedToday が属する日（yyyy-MM-dd）
    public var day: String

    // 今日の予定。日付が変わると他の今日のデータと一緒に消える
    public var meetings: [MeetingBlock] = []
    /// 開始時刻を過ぎて MTG モードに切り替えた予定（手動で早めに終えても、もう一度入らないように）
    public var startedMeetingIDs: [UUID] = []
    /// 今日は何時まで
    public var workdayEnd: Date?
    /// 今日だけの目標回数（nil なら設定の値）
    public var targetOverride: Int?

    public var isPaused: Bool { pausedRemaining != nil }

    public init(day: String) { self.day = day }

    /// 項目を足しても、以前に保存した状態を読めるように
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        day = try c.decode(String.self, forKey: .day)
        phase = try c.decodeIfPresent(Phase.self, forKey: .phase) ?? .idle
        endsAt = try c.decodeIfPresent(Date.self, forKey: .endsAt)
        pausedRemaining = try c.decodeIfPresent(TimeInterval.self, forKey: .pausedRemaining)
        focusStartedAt = try c.decodeIfPresent(Date.self, forKey: .focusStartedAt)
        currentTask = try c.decodeIfPresent(String.self, forKey: .currentTask)
        completedToday = try c.decodeIfPresent(Int.self, forKey: .completedToday) ?? 0
        meetings = try c.decodeIfPresent([MeetingBlock].self, forKey: .meetings) ?? []
        startedMeetingIDs = try c.decodeIfPresent([UUID].self, forKey: .startedMeetingIDs) ?? []
        workdayEnd = try c.decodeIfPresent(Date.self, forKey: .workdayEnd)
        targetOverride = try c.decodeIfPresent(Int.self, forKey: .targetOverride)
    }
}

public enum TimerEvent: Equatable, Sendable {
    case focusCompleted(task: String?, startedAt: Date, endedAt: Date)
    case breakStarted(Phase)
    case breakEnded
    case dayRolledOver
    case meetingEnded
    /// この作業でちょうど1日の目標回数に届いた
    case targetReached
    /// 自動再開の設定で、休憩明けにそのまま次の作業が始まった
    case focusAutoStarted
    /// 予定していた MTG の開始時刻になった（作業中だった場合は中断された）
    case meetingStarted(MeetingBlock, interruptedFocus: Bool)
    /// 終業時刻になって、今日はここまでになった
    case workdayEnded
}

public struct TimerEngine: Sendable {
    public var settings: PomodoroSettings
    public internal(set) var state: TimerState
    private let calendar: Calendar

    public init(settings: PomodoroSettings, state: TimerState? = nil, now: Date = Date(), calendar: Calendar = .current) {
        self.settings = settings
        self.calendar = calendar
        self.state = state ?? TimerState(day: Self.dayKey(now, calendar))
    }

    /// 今日の目標回数（今日だけの上書きがあればそちら）
    /// 範囲外の値が保存されていても、ここで丸める
    public var dailyTarget: Int {
        let range = PomodoroSettings.dailyTargetRange
        return min(max(state.targetOverride ?? settings.dailyTarget, range.lowerBound), range.upperBound)
    }

    public var isTargetReached: Bool { state.completedToday >= dailyTarget }

    /// 今から作業を始めたときに数えられる完了回数（日付が変わっていれば 0）
    public func completedCount(asOf now: Date) -> Int {
        Self.dayKey(now, calendar) != state.day && !state.phase.isRunning ? 0 : state.completedToday
    }

    /// 目標を超えて続けている回数（目標到達後の作業中なら、その作業も含む）
    public var extraSessions: Int {
        let running = state.phase == .focus ? 1 : 0
        return max(0, state.completedToday + running - dailyTarget)
    }

    public func remaining(now: Date) -> TimeInterval {
        if let paused = state.pausedRemaining { return paused }
        guard let endsAt = state.endsAt else { return 0 }
        return max(0, endsAt.timeIntervalSince(now))
    }

    /// 切り上げ表示（ceil(残り / step)）が次に変わるまでの秒数。
    /// 表示の切り替わり直後に起きるタイマーを組むのに使う
    public static func secondsUntilDisplayChange(remaining: TimeInterval, step: TimeInterval) -> TimeInterval {
        guard remaining > 0 else { return 0 }
        return remaining - ((remaining / step).rounded(.up) - 1) * step
    }

    // MARK: - 操作

    public mutating func startFocus(task: String?, now: Date) {
        rolloverIfNeeded(now: now)
        setTask(task)
        state.phase = .focus
        state.focusStartedAt = now
        state.pausedRemaining = nil
        state.endsAt = now.addingTimeInterval(settings.duration(of: .focus))
    }

    public mutating func setTask(_ task: String?) {
        let trimmed = task?.trimmingCharacters(in: .whitespacesAndNewlines)
        state.currentTask = (trimmed?.isEmpty ?? true) ? nil : trimmed
    }

    public mutating func pause(now: Date) {
        guard state.phase.isRunning, !state.isPaused else { return }
        state.pausedRemaining = remaining(now: now)
        state.endsAt = nil
    }

    public mutating func resume(now: Date) {
        guard let paused = state.pausedRemaining else { return }
        state.endsAt = now.addingTimeInterval(paused)
        state.pausedRemaining = nil
    }

    /// 作業を途中でやめる（回数に数えない）
    public mutating func abortFocus() {
        guard state.phase == .focus else { return }
        state.phase = .idle
        clearTiming()
    }

    public mutating func skipBreak(now: Date) {
        guard state.phase.isBreak else { return }
        state.phase = .awaitingFocus
        clearTiming()
    }

    /// MTG に入る。作業中なら中断扱い（回数に数えない）。minutes が nil なら手動終了まで
    public mutating func startMeeting(minutes: Int?, now: Date) {
        state.phase = .meeting
        clearTiming()
        if let minutes {
            let range = PomodoroSettings.meetingMinutesRange
            state.endsAt = now.addingTimeInterval(TimeInterval(min(max(minutes, range.lowerBound), range.upperBound) * 60))
        }
    }

    /// MTG を終えて「作業を始めますか？」へ
    public mutating func endMeeting() {
        guard state.phase == .meeting else { return }
        state.phase = .awaitingFocus
        clearTiming()
    }

    /// 「今日はここまで」
    public mutating func endDay() {
        state.phase = .dayEnded
        clearTiming()
    }

    /// 回数を0に戻して一日をやり直す
    public mutating func resetDay(now: Date) {
        state = TimerState(day: Self.dayKey(now, calendar))
    }

    /// 表示の更新時・予定の時刻・スリープ復帰時に呼ぶ。時間切れならフェーズを1段進める
    @discardableResult
    public mutating func tick(now: Date) -> [TimerEvent] {
        var events: [TimerEvent] = []
        if rolloverIfNeeded(now: now) { events.append(.dayRolledOver) }

        // 予定の MTG は、作業中・休憩中・一時停止中でも開始時刻に割り込む（会議に入れないのが一番困るため）
        if let block = meetingToStart(now: now) {
            let interrupted = state.phase == .focus
            state.phase = .meeting
            clearTiming()
            state.endsAt = block.end
            state.startedMeetingIDs.append(block.id)
            events.append(.meetingStarted(block, interruptedFocus: interrupted))
            return events
        }

        // 終業時刻を過ぎたら、待機中・休憩中はその場で今日を終える（作業中・MTG 中は終わるのを待つ）
        if isPastWorkdayEnd(now), [.idle, .awaitingFocus, .shortBreak, .longBreak].contains(state.phase) {
            endDay()
            events.append(.workdayEnded)
            return events
        }

        guard !state.isPaused, let endsAt = state.endsAt, now >= endsAt else { return events }

        switch state.phase {
        case .focus:
            state.completedToday += 1
            events.append(.focusCompleted(task: state.currentTask, startedAt: state.focusStartedAt ?? endsAt, endedAt: now))
            if state.completedToday == dailyTarget { events.append(.targetReached) }
            if isPastWorkdayEnd(now) {
                endDay()
                events.append(.workdayEnded)
                return events
            }
            let breakPhase: Phase = state.completedToday % max(1, settings.longBreakInterval) == 0 ? .longBreak : .shortBreak
            state.phase = breakPhase
            state.focusStartedAt = nil
            // スリープ明けでも休憩はちゃんと取らせるため、起点は「今」
            state.endsAt = now.addingTimeInterval(settings.breakDuration(afterSession: state.completedToday))
            events.append(.breakStarted(breakPhase))
        case .shortBreak, .longBreak:
            state.phase = .awaitingFocus
            clearTiming()
            events.append(.breakEnded)
            // 目標達成後・次の予定に収まらないとき・休憩の終わりから時間が経っているとき（席を外している）は自動で始めない
            if settings.autoStartFocus, !isTargetReached, focusConflict(now: now) == nil,
               now.timeIntervalSince(endsAt) < Self.autoStartGrace {
                startFocus(task: state.currentTask, now: now)
                events.append(.focusAutoStarted)
            }
        case .meeting:
            state.phase = .awaitingFocus
            clearTiming()
            events.append(.meetingEnded)
            if isPastWorkdayEnd(now) {
                endDay()
                events.append(.workdayEnded)
            }
        default:
            break
        }
        return events
    }

    // MARK: - 内部

    mutating func clearTiming() {
        state.endsAt = nil
        state.pausedRemaining = nil
        state.focusStartedAt = nil
    }

    /// 日付が変わっていて、かつタイマーが走っていなければ回数をリセット
    @discardableResult
    mutating func rolloverIfNeeded(now: Date) -> Bool {
        let today = Self.dayKey(now, calendar)
        guard today != state.day, !state.phase.isRunning else { return false }
        let task = state.currentTask
        state = TimerState(day: today)
        state.currentTask = task
        return true
    }

    /// 休憩の終わりからこれ以上経って気づいた場合は、席を外していたとみなす
    static let autoStartGrace: TimeInterval = 60

    static func dayKey(_ date: Date, _ calendar: Calendar) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year!, c.month!, c.day!)
    }
}
