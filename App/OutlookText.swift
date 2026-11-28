import Foundation
import PomodoroCore

/// 見通しの一行。例: 「目標8回 → 18:02 ごろ終了」「18:00 までにあと 3 回（目標に届きません）」
func outlookSummary(_ outlook: AppModel.Outlook, target: Int) -> String {
    let n = outlook.remainingToTarget
    if let finish = outlook.targetFinish {
        let time = formatTimeOfDay(finish)
        return n == target
            ? L("目標\(n)回 → \(time) ごろ終了", "\(n) sessions → done ~\(time)")
            : L("残り\(n)回 → \(time) ごろ終了", "\(n) left → done ~\(time)")
    }
    let end = outlook.workdayEnd.map { formatTimeOfDay($0) } ?? ""
    let capacity = outlook.capacity ?? 0
    return L("\(end) までにあと \(capacity) 回（目標に届きません）", "\(capacity) more by \(end) (short of goal)")
}

/// 今から作業を始めると予定にぶつかるときの注意
func conflictWarning(_ conflict: FocusConflict) -> String {
    switch conflict {
    case let .meeting(block, available):
        let start = formatTimeOfDay(block.start)
        let minutes = Int(available / 60)
        return L("\(start) の MTG まで \(minutes) 分です。作業は途中で中断されます",
                 "Meeting at \(start) in \(minutes) min. This session will be cut short")
    case let .workdayEnd(end, available):
        let time = formatTimeOfDay(end)
        let minutes = Int(available / 60)
        return L("終業 \(time) まで \(minutes) 分です。最後まで終わりません",
                 "Workday ends at \(time) in \(minutes) min. This session won't finish")
    }
}

/// MTG の予定の一行。例: 「13:00–14:00 定例」
func meetingLine(_ block: MeetingBlock) -> String {
    let range = "\(formatTimeOfDay(block.start))–\(formatTimeOfDay(block.end))"
    return block.title.map { "\(range) \($0)" } ?? range
}
