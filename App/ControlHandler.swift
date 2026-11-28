import Foundation
import PomodoLockControl
import PomodoroCore

/// CLI・MCP サーバーからのリクエストを AppModel の操作に変換する
@MainActor
struct ControlHandler {
    static let allowAISkipBreakKey = "allowAISkipBreak"

    static var allowAISkipBreak: Bool { UserDefaults.standard.bool(forKey: allowAISkipBreakKey) }

    let model: AppModel
    /// 状態を変えたときに本人へ知らせる
    let notify: (String) -> Void

    func handle(_ request: ControlRequest) -> ControlResponse {
        var response = perform(request)
        if response.ok, !request.command.isReadOnly, let message = response.message {
            notify(message)
        }
        if response.status == nil, request.command != .getSettings { response.status = status() }
        return response
    }

    // MARK: - 各操作

    private func perform(_ r: ControlRequest) -> ControlResponse {
        let state = model.state
        switch r.command {
        case .getStatus:
            return ControlResponse(ok: true, message: summary())

        case .getPlan:
            var response = ControlResponse(ok: true)
            let entries = plan()
            response.plan = entries
            response.message = entries.isEmpty
                ? L("この先の予定はありません", "Nothing planned")
                : entries.map(planLine).joined(separator: "\n")
            return response

        case .startFocus:
            if state.phase.isBreak, let refusal = breakRefusal() { return refusal }
            model.startFocus(task: r.task)
            var message = L("作業を開始しました", "Started a focus session")
            if let end = model.state.endsAt { message += L("（〜\(formatTimeOfDay(end))）", " (until \(formatTimeOfDay(end)))") }
            if let conflict = model.engine.focusConflict(now: model.state.focusStartedAt ?? Date()) {
                message += "\n" + conflictWarning(conflict)
            }
            return ControlResponse(ok: true, message: message)

        case .pause:
            guard state.phase.isRunning, !state.isPaused else {
                return .failure(L("一時停止できるのは作業中か休憩中だけです", "Nothing running to pause"))
            }
            model.togglePause()
            return ControlResponse(ok: true, message: L("一時停止しました", "Paused"))

        case .resume:
            guard state.isPaused else { return .failure(L("一時停止していません", "Not paused")) }
            model.togglePause()
            return ControlResponse(ok: true, message: L("再開しました", "Resumed"))

        case .abortFocus:
            guard state.phase == .focus else { return .failure(L("作業中ではありません", "No focus session running")) }
            model.abortFocus()
            return ControlResponse(ok: true, message: L("作業を中止しました（回数に数えません）", "Aborted the session (not counted)"))

        case .setTask:
            let task = r.task?.trimmingCharacters(in: .whitespacesAndNewlines)
            model.setTask(task?.isEmpty == true ? nil : task)
            return ControlResponse(ok: true, message: model.state.currentTask.map { L("作業名を「\($0)」にしました", "Task set to \"\($0)\"") }
                ?? L("作業名を消しました", "Cleared the task"))

        case .addMeeting:
            guard let start = r.start, let end = r.end else { return .failure(L("開始と終了の時刻が必要です", "start and end are required")) }
            do {
                try model.addMeeting(start: start, end: end, title: r.title)
            } catch ScheduleError.endNotAfterStart {
                return .failure(L("終了は開始より後の時刻にしてください", "end must be after start"))
            } catch {
                return .failure(L("もう終わっている時間帯です", "That time has already passed"))
            }
            let block = MeetingBlock(start: start, end: end, title: r.title?.isEmpty == true ? nil : r.title)
            return ControlResponse(ok: true, message: L("MTG \(meetingLine(block)) を追加しました", "Added meeting \(meetingLine(block))"))

        case .removeMeeting:
            guard let id = r.id, let block = state.meetings.first(where: { $0.id == id }) else {
                return .failure(L("その ID の予定はありません", "No meeting with that id"))
            }
            model.removeMeeting(id: id)
            return ControlResponse(ok: true, message: L("MTG \(meetingLine(block)) を削除しました", "Removed meeting \(meetingLine(block))"))

        case .clearMeetings:
            state.meetings.forEach { model.removeMeeting(id: $0.id) }
            return ControlResponse(ok: true, message: L("今日の MTG の予定をすべて削除しました", "Removed all of today's meetings"))

        case .startMeeting:
            if state.phase.isBreak, let refusal = breakRefusal() { return refusal }
            if let minutes = r.minutes, !ControlLimits.meetingMinutes.contains(minutes) {
                let max = ControlLimits.meetingMinutes.upperBound
                return .failure(L("分は 1〜\(max) にしてください", "minutes must be 1 to \(max)"))
            }
            model.startMeeting(minutes: r.minutes)
            return ControlResponse(ok: true, message: r.minutes.map { L("\($0) 分の MTG モードに入りました", "Meeting mode for \($0) min") }
                ?? L("MTG モードに入りました", "Meeting mode on"))

        case .endMeeting:
            guard state.phase == .meeting else { return .failure(L("MTG 中ではありません", "Not in a meeting")) }
            model.endMeeting()
            return ControlResponse(ok: true, message: L("MTG を終了しました", "Meeting ended"))

        case .setWorkdayEnd:
            if r.clear == true {
                model.setWorkdayEnd(nil)
                return ControlResponse(ok: true, message: L("終業時刻を解除しました", "Cleared the workday end"))
            }
            guard let time = r.time else { return .failure(L("時刻が必要です", "time is required")) }
            guard time > Date() else { return .failure(L("もう過ぎた時刻です", "That time has already passed")) }
            model.setWorkdayEnd(time)
            var message = L("終業時刻を \(formatTimeOfDay(time)) にしました", "Workday ends at \(formatTimeOfDay(time))")
            if let capacity = model.outlook()?.capacity { message += L("（あと \(capacity) 回できます）", " (\(capacity) more sessions fit)") }
            return ControlResponse(ok: true, message: message)

        case .setTodayTarget:
            if r.clear == true {
                model.setTargetOverride(nil)
                return ControlResponse(ok: true, message: L("今日の目標を設定の \(model.engine.dailyTarget) 回に戻しました", "Today's goal is back to \(model.engine.dailyTarget)"))
            }
            guard let target = r.target, ControlLimits.dailyTarget.contains(target) else {
                let max = ControlLimits.dailyTarget.upperBound
                return .failure(L("目標は 1〜\(max) 回にしてください", "target must be 1 to \(max)"))
            }
            model.setTargetOverride(target)
            return ControlResponse(ok: true, message: L("今日の目標を \(target) 回にしました", "Today's goal set to \(target)"))

        case .endDay:
            model.endDay()
            return ControlResponse(ok: true, message: L("今日はここまでにしました", "Done for today"))

        case .resetDay:
            model.resetDay()
            return ControlResponse(ok: true, message: L("今日の回数をリセットしました", "Reset today's count"))

        case .getSettings:
            var response = ControlResponse(ok: true, message: L("現在の設定です", "Current settings"))
            response.settings = settingsValues()
            return response

        case .updateSettings:
            return updateSettings(r.settings ?? SettingsValues())

        case .skipBreak:
            guard state.phase.isBreak else { return .failure(L("休憩中ではありません", "Not on a break")) }
            if let refusal = breakRefusal() { return refusal }
            model.skipBreak()
            return ControlResponse(ok: true, message: L("休憩をスキップしました", "Skipped the break"))
        }
    }

    /// 休憩を終わらせる操作を、設定で許可していなければ断る
    private func breakRefusal() -> ControlResponse? {
        guard !Self.allowAISkipBreak else { return nil }
        return .failure(L("休憩中です。AI からの休憩スキップは許可されていません（アプリの設定「AI 連携」で変更できます）",
                          "On a break. Skipping breaks from AI is not allowed (change it in the app's settings)."))
    }

    private func updateSettings(_ values: SettingsValues) -> ControlResponse {
        guard !values.isEmpty else { return .failure(L("変更する設定がありません", "No settings to change")) }
        guard values.allowAISkipBreak == nil else {
            return .failure(L("「AI からの休憩スキップを許可」はアプリの設定画面でだけ変えられます",
                              "allowAISkipBreak can only be changed in the app"))
        }
        func check(_ value: Int?, _ range: ClosedRange<Int>, _ name: String) -> String? {
            guard let value, !range.contains(value) else { return nil }
            return "\(name): \(range.lowerBound)〜\(range.upperBound)"
        }
        let problems = [
            check(values.focusMinutes, 1...180, "focusMinutes"),
            check(values.shortBreakMinutes, 1...60, "shortBreakMinutes"),
            check(values.longBreakMinutes, 1...120, "longBreakMinutes"),
            check(values.longBreakInterval, 1...12, "longBreakInterval"),
            check(values.dailyTarget, ControlLimits.dailyTarget, "dailyTarget"),
        ].compactMap { $0 }
        guard problems.isEmpty else { return .failure(L("範囲外の値があります: ", "Out of range: ") + problems.joined(separator: ", ")) }
        if let language = values.language, AppLanguage(rawValue: language) == nil {
            return .failure(L("language は system / ja / en のどれかです", "language must be system, ja or en"))
        }

        var settings = model.settings
        if let v = values.focusMinutes { settings.focusMinutes = v }
        if let v = values.shortBreakMinutes { settings.shortBreakMinutes = v }
        if let v = values.longBreakMinutes { settings.longBreakMinutes = v }
        if let v = values.longBreakInterval { settings.longBreakInterval = v }
        if let v = values.dailyTarget { settings.dailyTarget = v }
        if let v = values.autoStartFocus { settings.autoStartFocus = v }
        let defaults = UserDefaults.standard
        if let v = values.soundEnabled { defaults.set(v, forKey: Sound.enabledKey) }
        if let v = values.showEndTime { defaults.set(v, forKey: StatusBarController.showEndTimeKey) }
        if let v = values.showSeconds { defaults.set(v, forKey: StatusBarController.showSecondsKey) }
        if let v = values.language { defaults.set(v, forKey: AppLanguage.defaultsKey) }
        model.updateSettings(settings)

        var response = ControlResponse(ok: true, message: L("設定を変更しました", "Settings updated"))
        response.settings = settingsValues()
        return response
    }

    // MARK: - 状態の書き出し

    private func settingsValues() -> SettingsValues {
        let s = model.settings
        var v = SettingsValues()
        v.focusMinutes = s.focusMinutes
        v.shortBreakMinutes = s.shortBreakMinutes
        v.longBreakMinutes = s.longBreakMinutes
        v.longBreakInterval = s.longBreakInterval
        v.dailyTarget = s.dailyTarget
        v.autoStartFocus = s.autoStartFocus
        v.soundEnabled = Sound.isEnabled
        v.showEndTime = StatusBarController.showEndTime
        v.showSeconds = StatusBarController.showSeconds
        v.language = AppLanguage.current.rawValue
        v.allowAISkipBreak = Self.allowAISkipBreak
        return v
    }

    private func status() -> StatusSnapshot {
        let now = Date()
        let state = model.state
        let outlook = model.outlook(now: now)
        let running = state.endsAt != nil || state.isPaused
        return StatusSnapshot(
            phase: state.phase.rawValue,
            paused: state.isPaused,
            remainingSeconds: running ? Int(model.engine.remaining(now: now).rounded(.up)) : nil,
            endsAt: state.endsAt,
            task: state.currentTask,
            completedToday: model.engine.completedCount(asOf: now),
            dailyTarget: model.engine.dailyTarget,
            dailyTargetIsTodayOnly: state.targetOverride != nil,
            meetings: state.meetings.map {
                MeetingEntry(id: $0.id, start: $0.start, end: $0.end, title: $0.title,
                             started: state.startedMeetingIDs.contains($0.id))
            },
            workdayEnd: state.workdayEnd,
            targetFinish: outlook?.targetFinish,
            sessionsLeftToday: outlook?.capacity,
            focusWarning: state.phase == .focus ? nil : model.engine.focusConflict(now: now).map(conflictWarning),
            now: now
        )
    }

    private func plan() -> [PlanEntry] {
        let now = Date()
        let remaining = model.engine.dailyTarget - model.engine.completedCount(asOf: now)
        let limit: Int? = model.state.workdayEnd == nil ? max(0, remaining) : nil
        return model.engine.timeline(now: now, limit: limit).map {
            PlanEntry(kind: $0.kind.rawValue, start: $0.start, end: $0.end, title: $0.title)
        }
    }

    private func planLine(_ entry: PlanEntry) -> String {
        let range = "\(formatTimeOfDay(entry.start))–\(formatTimeOfDay(entry.end))"
        switch entry.kind {
        case "focus": return range + " " + L("作業", "Focus")
        case "rest": return range + " " + L("休憩", "Break")
        default: return range + " MTG" + (entry.title.map { " \($0)" } ?? "")
        }
    }

    /// 人が読む状態の要約
    private func summary() -> String {
        let state = model.state
        let now = Date()
        let remaining = formatClock(model.engine.remaining(now: now))
        var lines: [String] = []
        var head: String
        switch state.phase {
        case .focus: head = L("作業中", "Focusing")
        case .shortBreak, .longBreak: head = L("休憩中", "On a break")
        case .meeting: head = L("MTG 中", "In a meeting")
        case .awaitingFocus: head = L("開始待ち", "Ready to start")
        case .idle: head = L("停止中", "Idle")
        case .dayEnded: head = L("今日は終了", "Done for today")
        }
        if state.isPaused { head += L("（一時停止中・残り \(remaining)）", " (paused, \(remaining) left)") }
        else if let end = state.endsAt { head += L("（残り \(remaining)・〜\(formatTimeOfDay(end))）", " (\(remaining) left, until \(formatTimeOfDay(end)))") }
        head += L("　今日 \(model.engine.completedCount(asOf: now)) / \(model.engine.dailyTarget) 回",
                  "  Today \(model.engine.completedCount(asOf: now)) / \(model.engine.dailyTarget)")
        lines.append(head)
        if let task = state.currentTask { lines.append(L("作業: \(task)", "Task: \(task)")) }
        for block in state.meetings where block.end > now { lines.append("MTG " + meetingLine(block)) }
        if let end = state.workdayEnd { lines.append(L("終業 \(formatTimeOfDay(end))", "Workday ends \(formatTimeOfDay(end))")) }
        if let outlook = model.outlook(now: now) { lines.append(outlookSummary(outlook, target: model.engine.dailyTarget)) }
        if state.phase != .focus, let conflict = model.engine.focusConflict(now: now) { lines.append(conflictWarning(conflict)) }
        return lines.joined(separator: "\n")
    }
}
