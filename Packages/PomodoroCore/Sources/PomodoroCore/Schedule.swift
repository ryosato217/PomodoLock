import Foundation

/// 今日の MTG の予定（時間帯）
public struct MeetingBlock: Codable, Equatable, Sendable, Identifiable {
    public var id: UUID
    public var start: Date
    public var end: Date
    public var title: String?

    public init(id: UUID = UUID(), start: Date, end: Date, title: String? = nil) {
        self.id = id
        self.start = start
        self.end = end
        self.title = title
    }
}

public enum ScheduleError: Error, Equatable, Sendable {
    /// 終了が開始より前（同じ）
    case endNotAfterStart
    /// もう終わっている時間帯
    case alreadyOver
}

/// 今から作業を始めると、予定にぶつかる
public enum FocusConflict: Equatable, Sendable {
    /// 作業の途中で MTG が始まる。available は MTG までの残り時間
    case meeting(MeetingBlock, available: TimeInterval)
    /// 作業の途中で終業時刻になる
    case workdayEnd(Date, available: TimeInterval)
}

/// 見通しの1区間
public struct PlanItem: Equatable, Sendable {
    public enum Kind: String, Sendable { case focus, rest, meeting }
    public var kind: Kind
    public var start: Date
    public var end: Date
    public var title: String?

    public init(kind: Kind, start: Date, end: Date, title: String? = nil) {
        self.kind = kind
        self.start = start
        self.end = end
        self.title = title
    }
}

/// 今日の見通し
public struct Projection: Equatable, Sendable {
    /// これからこなせる作業の回数（実行中の作業も含む）
    public var sessions: Int
    /// 最後の作業が終わる時刻
    public var finish: Date?
    /// 指定した回数まで届くか
    public var reachesLimit: Bool
}

extension TimerEngine {
    // MARK: - 予定の操作

    @discardableResult
    public mutating func addMeeting(start: Date, end: Date, title: String?, now: Date) throws -> MeetingBlock {
        guard end > start else { throw ScheduleError.endNotAfterStart }
        guard end > now else { throw ScheduleError.alreadyOver }
        rolloverIfNeeded(now: now)
        let trimmed = title?.trimmingCharacters(in: .whitespacesAndNewlines)
        let block = MeetingBlock(start: start, end: end, title: (trimmed?.isEmpty ?? true) ? nil : trimmed)
        state.meetings.append(block)
        state.meetings.sort { $0.start < $1.start }
        return block
    }

    /// 予定を消す。その MTG の最中なら MTG モードも終える
    @discardableResult
    public mutating func removeMeeting(id: UUID, now: Date) -> Bool {
        guard let index = state.meetings.firstIndex(where: { $0.id == id }) else { return false }
        let block = state.meetings.remove(at: index)
        if state.phase == .meeting, state.endsAt == block.end, state.startedMeetingIDs.contains(block.id) {
            endMeeting()
        }
        return true
    }

    public mutating func clearMeetings(now: Date) {
        for block in state.meetings { removeMeeting(id: block.id, now: now) }
    }

    /// 終業時刻を決める（nil で解除）
    public mutating func setWorkdayEnd(_ end: Date?, now: Date) {
        rolloverIfNeeded(now: now)
        state.workdayEnd = end
    }

    /// 今日だけの目標回数を決める（nil で設定の値に戻す）
    public mutating func setTargetOverride(_ target: Int?, now: Date) {
        rolloverIfNeeded(now: now)
        let range = PomodoroSettings.dailyTargetRange
        state.targetOverride = target.map { min(max($0, range.lowerBound), range.upperBound) }
    }

    // MARK: - 予定の判定

    /// 開始時刻を過ぎていて、まだ MTG モードに入っていない予定
    func meetingToStart(now: Date) -> MeetingBlock? {
        guard state.phase != .dayEnded else { return nil }
        return state.meetings.first {
            $0.start <= now && now < $0.end && !state.startedMeetingIDs.contains($0.id)
        }
    }

    func isPastWorkdayEnd(_ now: Date) -> Bool {
        state.workdayEnd.map { now >= $0 } ?? false
    }

    /// 今の作業が終わるまでの秒数。終わったらそのまま休憩に入るときだけ返す
    /// （作業中でない・一時停止中・終業時刻を過ぎて終わる作業は nil）
    public func secondsUntilBreak(now: Date) -> TimeInterval? {
        guard state.phase == .focus, !state.isPaused, let endsAt = state.endsAt, !isPastWorkdayEnd(endsAt) else { return nil }
        return max(0, endsAt.timeIntervalSince(now))
    }

    /// 今から作業を始めたとき、終わる前に予定にぶつかるか
    public func focusConflict(now: Date) -> FocusConflict? {
        let end = now.addingTimeInterval(settings.duration(of: .focus))
        if let block = state.meetings.first(where: { $0.end > now && $0.start < end && !state.startedMeetingIDs.contains($0.id) }) {
            return .meeting(block, available: max(0, block.start.timeIntervalSince(now)))
        }
        if let workdayEnd = state.workdayEnd, end > workdayEnd {
            return .workdayEnd(workdayEnd, available: max(0, workdayEnd.timeIntervalSince(now)))
        }
        return nil
    }

    /// 予定の時刻のうち、次に来るもの。待機中でもこの時刻にだけ起きればよい
    public func nextScheduledTime(after now: Date) -> Date? {
        guard state.phase != .dayEnded else { return nil }
        let starts = state.meetings
            .filter { !state.startedMeetingIDs.contains($0.id) && $0.end > now }
            .map { max($0.start, now) }
        let workday = state.workdayEnd.flatMap { $0 > now ? $0 : nil }
        return (starts + [workday].compactMap { $0 }).min()
    }

    // MARK: - 見通し

    /// 今の状態から、作業を limit 回（nil なら終業時刻まで）続けたときの見通し。
    /// MTG にぶつかる作業は MTG の後にずらし、終業時刻を越える作業は数えない
    public func projection(now: Date, limit: Int?) -> Projection {
        let items = timeline(now: now, limit: limit)
        let focuses = items.filter { $0.kind == .focus }
        let count = focuses.count
        return Projection(sessions: count, finish: focuses.last?.end, reachesLimit: limit.map { count >= $0 } ?? false)
    }

    /// これからの流れ（作業・休憩・MTG がいつか）。実行中のフェーズも先頭に含む
    public func timeline(now: Date, limit: Int?) -> [PlanItem] {
        guard state.phase != .dayEnded, limit != nil || state.workdayEnd != nil else { return [] }
        let focus = settings.duration(of: .focus)
        var completed = completedCount(asOf: now)
        var items: [PlanItem] = []
        var t = now
        var breakPending = false
        let currentEnd = state.endsAt ?? now.addingTimeInterval(state.pausedRemaining ?? 0)

        switch state.phase {
        case .focus:
            items.append(PlanItem(kind: .focus, start: now, end: currentEnd))
            t = currentEnd
            completed += 1
            breakPending = true
        case .shortBreak, .longBreak:
            items.append(PlanItem(kind: .rest, start: now, end: currentEnd))
            t = currentEnd
        case .meeting:
            let end = state.endsAt ?? now
            items.append(PlanItem(kind: .meeting, start: now, end: end))
            t = end
        default:
            break
        }

        var count = items.filter { $0.kind == .focus }.count
        // 渡された limit が大きすぎても、100 回で打ち切る
        while count < min(limit ?? 100, 100) {
            if breakPending {
                let end = t.addingTimeInterval(settings.breakDuration(afterSession: completed))
                items.append(PlanItem(kind: .rest, start: t, end: end))
                t = end
            }
            // 収まらない MTG があれば、その後ろへ
            while let block = state.meetings.first(where: { $0.end > t && $0.start < t.addingTimeInterval(focus) }) {
                items.append(PlanItem(kind: .meeting, start: max(block.start, t), end: block.end, title: block.title))
                t = block.end
            }
            if let workdayEnd = state.workdayEnd, t.addingTimeInterval(focus) > workdayEnd { break }
            items.append(PlanItem(kind: .focus, start: t, end: t.addingTimeInterval(focus)))
            t = t.addingTimeInterval(focus)
            completed += 1
            count += 1
            breakPending = true
        }
        return items
    }
}
