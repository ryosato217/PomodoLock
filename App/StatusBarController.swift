import AppKit
import KeyboardShortcuts
import PomodoroCore

/// メニューバーの残り時間表示とメニュー
@MainActor
final class StatusBarController: NSObject, NSMenuDelegate {
    struct Actions {
        var showTaskEntry: () -> Void
        var showSchedule: () -> Void
        var showSettings: () -> Void
    }

    private let model: AppModel
    private let actions: Actions
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let menu = NSMenu()

    init(model: AppModel, actions: Actions) {
        self.model = model
        self.actions = actions
        super.init()
        menu.delegate = self
        item.menu = menu
        refresh()
    }

    private var lastIconKey: String?
    private var lastTitle: String?
    private static let titleFont = NSFont.monospacedDigitSystemFont(ofSize: NSFont.systemFontSize, weight: .medium)

    /// 毎秒呼ばれるので、表示が変わったときだけ描き直す
    func refresh() {
        guard let button = item.button else { return }
        let state = model.state

        let color = Self.color(for: state.phase)
        let iconKey = "\(state.phase.rawValue)-\(state.isPaused)"
        if iconKey != lastIconKey {
            button.image = state.isPaused ? Self.pauseIcon(color: color) : Self.dot(color: color)
            button.imagePosition = .imageLeading
            lastIconKey = iconKey
        }

        var text: String
        switch state.phase {
        case .focus: text = (model.engine.extraSessions > 0 ? L(" 延長 ", " Extra ") : " ") + menuClock
        case .shortBreak, .longBreak: text = " " + menuClock
        case .meeting: text = state.endsAt == nil ? " MTG" : " MTG " + menuClock
        case .awaitingFocus: text = L(" 開始待ち", " Ready")
        case .dayEnded: text = L(" 終了", " Done")
        case .idle: text = ""
        }
        if Self.showEndTime, let endsAt = state.endsAt {
            let time = Self.endTimeFormatter.string(from: endsAt)
            // 日本語の「〜」は「まで」と読めるが、英語の ~ は「約」と読まれるので言語で分ける
            text += L(" (~\(time))", " → \(time)")
        }
        if let task = state.currentTask, state.phase != .dayEnded {
            text += "  " + Self.truncate(task, 16)
        }
        if text != lastTitle {
            button.attributedTitle = NSAttributedString(string: text, attributes: [.font: Self.titleFont])
            lastTitle = text
        }
    }

    /// 既定は mm:ss。秒表示をオフにすると分単位（最後の1分だけ秒）になり、
    /// メニューバーの描き直しが1分に1回に減る
    static let showSecondsKey = "showSeconds"

    static var showSeconds: Bool {
        UserDefaults.standard.object(forKey: showSecondsKey) as? Bool ?? true
    }

    static let showEndTimeKey = "showEndTime"

    static var showEndTime: Bool {
        UserDefaults.standard.object(forKey: showEndTimeKey) as? Bool ?? true
    }

    private static let endTimeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "HH:mm"
        return formatter
    }()

    private var menuClock: String {
        let remaining = model.remaining
        if Self.showSeconds || remaining <= 60 { return formatClock(remaining) }
        return "\(Int((remaining / 60).rounded(.up)))m"
    }

    /// 一時停止中もフェーズの色は保つ（何を止めているか分かるように）
    static func color(for phase: Phase) -> NSColor {
        switch phase {
        case .focus: .systemRed
        case .shortBreak, .longBreak: .systemGreen
        case .awaitingFocus: .systemOrange
        case .meeting: .systemBlue
        case .idle, .dayEnded: .systemGray
        }
    }

    private static func truncate(_ s: String, _ limit: Int) -> String {
        s.count <= limit ? s : String(s.prefix(limit - 1)) + "…"
    }

    // テンプレート画像にしないことで、メニューバーでも色が付く
    private static func dot(color: NSColor) -> NSImage {
        icon { rect in
            color.setFill()
            NSBezierPath(ovalIn: rect.insetBy(dx: 2, dy: 2)).fill()
        }
    }

    /// 一時停止アイコン（縦棒2本）
    private static func pauseIcon(color: NSColor) -> NSImage {
        icon { rect in
            color.setFill()
            let barWidth: CGFloat = 3.5
            let height = rect.height - 3
            for x in [rect.midX - barWidth - 1.25, rect.midX + 1.25] {
                NSBezierPath(roundedRect: NSRect(x: x, y: 1.5, width: barWidth, height: height),
                             xRadius: 1, yRadius: 1).fill()
            }
        }
    }

    private static func icon(_ draw: @escaping (NSRect) -> Void) -> NSImage {
        let image = NSImage(size: NSSize(width: 14, height: 14), flipped: false) { rect in
            draw(rect)
            return true
        }
        image.isTemplate = false
        return image
    }

    // MARK: - Menu

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        let state = model.state

        let progress = L("今日", "Today") + " \(state.completedToday) / \(model.engine.dailyTarget)"
            + (model.engine.isTargetReached ? L("  目標達成", "  Goal reached") : "")
        menu.addItem(disabled(progress))
        if let task = state.currentTask { menu.addItem(disabled(L("作業: \(task)", "Task: \(task)"))) }
        menu.addItem(.separator())

        switch state.phase {
        case .idle, .awaitingFocus, .dayEnded:
            let start = action(L("作業を開始…", "Start Focus…"), key: .taskEntry) { [weak self] in self?.actions.showTaskEntry() }
            if let outlook = model.outlook() {
                // 押す前に「今から始めると何時に終わるか」が分かるよう、右に薄く添える
                let title = NSMutableAttributedString(string: start.title)
                title.append(NSAttributedString(
                    string: "   " + outlookSummary(outlook, target: model.engine.dailyTarget),
                    attributes: [.foregroundColor: NSColor.secondaryLabelColor]
                ))
                start.attributedTitle = title
            }
            menu.addItem(start)
        case .focus:
            menu.addItem(action(L("作業名を変更…", "Change Task…"), key: .taskEntry) { [weak self] in self?.actions.showTaskEntry() })
            menu.addItem(action(state.isPaused ? L("再開", "Resume") : L("一時停止", "Pause"), key: .togglePause) { [weak self] in self?.model.togglePause() })
            menu.addItem(action(L("この作業を中止（回数に数えない）", "Abort Session (Not Counted)")) { [weak self] in self?.model.abortFocus() })
        case .shortBreak, .longBreak:
            menu.addItem(action(state.isPaused ? L("再開", "Resume") : L("一時停止", "Pause"), key: .togglePause) { [weak self] in self?.model.togglePause() })
        case .meeting:
            break
        }
        if state.currentTask != nil, state.phase != .dayEnded {
            menu.addItem(action(L("作業名をクリア", "Clear Task")) { [weak self] in self?.model.setTask(nil) })
        }

        menu.addItem(.separator())
        // 今日の予定
        if let end = state.workdayEnd {
            var line = L("終業 \(formatTimeOfDay(end))", "Workday ends \(formatTimeOfDay(end))")
            if let capacity = model.outlook()?.capacity {
                line += L("・あと \(capacity) 回", " · \(capacity) more")
            }
            menu.addItem(disabled(line))
        }
        for block in state.meetings where block.end > Date() {
            menu.addItem(disabled("MTG " + meetingLine(block)))
        }
        menu.addItem(action(L("今日の予定…", "Today's Schedule…")) { [weak self] in self?.actions.showSchedule() })
        if state.phase == .meeting {
            menu.addItem(action(L("MTG 終了", "End Meeting"), key: .toggleMeeting) { [weak self] in self?.model.endMeeting() })
        } else {
            let meeting = NSMenuItem(title: L("MTG 中にする", "Start Meeting"), action: nil, keyEquivalent: "")
            let sub = NSMenu()
            sub.addItem(action(L("終わるまで（手動で終了）", "Until I End It"), key: .toggleMeeting) { [weak self] in self?.model.startMeeting(minutes: nil) })
            for minutes in [30, 60, 90] {
                sub.addItem(action(L("\(minutes) 分", "\(minutes) min")) { [weak self] in self?.model.startMeeting(minutes: minutes) })
            }
            meeting.submenu = sub
            menu.addItem(meeting)
        }

        menu.addItem(.separator())
        if state.phase != .dayEnded {
            menu.addItem(action(L("今日はここまで", "Done for Today")) { [weak self] in self?.model.endDay() })
        }
        menu.addItem(action(L("今日をリセット（回数を0に）…", "Reset Today (Count to 0)…")) { [weak self] in self?.confirmReset() })
        menu.addItem(.separator())
        let endTime = action(L("終了時刻を表示", "Show End Time")) { [weak self] in
            UserDefaults.standard.set(!Self.showEndTime, forKey: Self.showEndTimeKey)
            self?.refresh()
        }
        endTime.state = Self.showEndTime ? .on : .off
        menu.addItem(endTime)
        let sound = action(L("通知音", "Sound")) {
            UserDefaults.standard.set(!Sound.isEnabled, forKey: Sound.enabledKey)
        }
        sound.state = Sound.isEnabled ? .on : .off
        menu.addItem(sound)
        let autoStart = action(L("休憩後に自動で再開", "Auto-Start After Break")) { [weak self] in
            guard let self else { return }
            var settings = self.model.settings
            settings.autoStartFocus.toggle()
            self.model.updateSettings(settings)
        }
        autoStart.state = model.settings.autoStartFocus ? .on : .off
        menu.addItem(autoStart)
        menu.addItem(action(L("設定…", "Settings…")) { [weak self] in self?.actions.showSettings() })
        menu.addItem(action(L("PomodoLock を終了", "Quit PomodoLock")) { NSApp.terminate(nil) })
    }

    private func confirmReset() {
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.messageText = L("今日の記録をリセットしますか？", "Reset today's progress?")
        alert.informativeText = L("完了回数が0に戻り、最初から始められます。完了した作業の履歴は残ります。", "The session count goes back to 0 so you can start over. Your session history is kept.")
        alert.addButton(withTitle: L("キャンセル", "Cancel"))
        alert.addButton(withTitle: L("リセット", "Reset"))
        if alert.runModal() == .alertSecondButtonReturn { model.resetDay() }
    }

    private func disabled(_ title: String) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        item.isEnabled = false
        return item
    }

    private func action(_ title: String, key: KeyboardShortcuts.Name? = nil, _ handler: @escaping () -> Void) -> NSMenuItem {
        let item = ClosureMenuItem(title: title, handler: handler)
        if let key { item.setShortcut(for: key) }
        return item
    }
}

final class ClosureMenuItem: NSMenuItem {
    private let handler: () -> Void

    init(title: String, handler: @escaping () -> Void) {
        self.handler = handler
        super.init(title: title, action: #selector(fire), keyEquivalent: "")
        target = self
    }

    required init(coder: NSCoder) { fatalError() }

    @objc private func fire() { handler() }
}
