import AppKit
import KeyboardShortcuts
import PomodoroCore
import ServiceManagement
import SwiftUI

/// 設定画面で編集中の設定。画面のどのタブからも同じものを見る。
/// AI・コマンド・メニューから設定が変わったら AppDelegate が最新の値に差し替える（古い値で上書きしないように）
@MainActor
final class SettingsDraft: ObservableObject {
    @Published var value: PomodoroSettings
    /// 画面で変えた設定を保存する
    let save: (PomodoroSettings) -> Void
    /// 表示に関わる設定（UserDefaults）を変えたあと、メニューバーなどに反映する
    let refreshDisplay: () -> Void
    /// 言語を変えたとき、タブの名前を付け直す
    var onLanguageChange: () -> Void = {}

    init(_ value: PomodoroSettings, save: @escaping (PomodoroSettings) -> Void, refreshDisplay: @escaping () -> Void) {
        self.value = value
        self.save = save
        self.refreshDisplay = refreshDisplay
    }
}

/// 設定画面。上に並ぶタブ（ツールバー）で項目を分ける。Mac の設定画面の標準的な形。
/// タブを切り替えると、窓の高さがそのタブの中身に合わせて変わる
@MainActor
final class SettingsTabController: NSTabViewController {
    private enum Tab: CaseIterable {
        case general, timer, shortcuts, ai

        var label: String {
            switch self {
            case .general: L("一般", "General")
            case .timer: L("タイマー", "Timer")
            case .shortcuts: L("ショートカット", "Shortcuts")
            case .ai: L("AI 連携", "AI")
            }
        }

        var symbol: String {
            switch self {
            case .general: "gearshape"
            case .timer: "timer"
            case .shortcuts: "keyboard"
            case .ai: "sparkles"
            }
        }
    }

    init(draft: SettingsDraft) {
        super.init(nibName: nil, bundle: nil)
        tabStyle = .toolbar
        for tab in Tab.allCases {
            let content: AnyView = switch tab {
            case .general: AnyView(GeneralSettingsPane(draft: draft))
            case .timer: AnyView(TimerSettingsPane(draft: draft))
            case .shortcuts: AnyView(ShortcutSettingsPane())
            case .ai: AnyView(AISettingsPane())
            }
            let controller = NSHostingController(rootView: content)
            controller.sizingOptions = [.preferredContentSize]
            let item = NSTabViewItem(viewController: controller)
            item.image = NSImage(systemSymbolName: tab.symbol, accessibilityDescription: nil)
            addTabViewItem(item)
        }
        relabel()
        selectedTabViewItemIndex = Tab.allCases.firstIndex(of: .timer) ?? 0
        draft.onLanguageChange = { [weak self] in self?.relabel() }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    /// タブの名前（と窓のタイトル）を今の表示言語で付け直す
    func relabel() {
        for (item, tab) in zip(tabViewItems, Tab.allCases) {
            item.label = tab.label
            item.viewController?.title = tab.label
        }
        view.window?.title = tabViewItems[selectedTabViewItemIndex].label
    }

    override func tabView(_ tabView: NSTabView, didSelect tabViewItem: NSTabViewItem?) {
        super.tabView(tabView, didSelect: tabViewItem)
        fitWindow(to: tabViewItem)
    }

    /// 窓の高さを選んだタブの中身に合わせる。上端の位置は動かさない
    func fitWindow(to item: NSTabViewItem?) {
        guard let window = view.window, let content = item?.viewController?.view else { return }
        let size = content.fittingSize
        guard size.height > 0 else { return }
        let contentRect = window.contentRect(forFrameRect: window.frame)
        guard abs(contentRect.height - size.height) > 0.5 || abs(contentRect.width - size.width) > 0.5 else { return }
        var frame = window.frameRect(forContentRect: NSRect(origin: .zero, size: size))
        frame.origin = NSPoint(x: window.frame.minX, y: window.frame.maxY - frame.height)
        window.setFrame(frame, display: true, animate: window.isVisible)
    }
}

// MARK: - 各タブ

/// どのタブも同じ幅にし、高さは中身に合わせる。画面より高くはしない（収まらない分はスクロール）
private struct SettingsPane<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        Form { content }
            .formStyle(.grouped)
            .frame(width: 460)
            .frame(maxHeight: Self.maxHeight)
            .fixedSize(horizontal: false, vertical: true)
    }

    /// 画面の見える範囲からタイトルバー・タブ・余白を引いた高さ
    private static var maxHeight: CGFloat {
        (NSScreen.main?.visibleFrame.height ?? 800) - 120
    }
}

private struct GeneralSettingsPane: View {
    @ObservedObject var draft: SettingsDraft
    @State private var launchAtLogin = SMAppService.mainApp.status == .enabled
    @AppStorage(StatusBarController.showSecondsKey) private var showSeconds = true
    @AppStorage(StatusBarController.showEndTimeKey) private var showEndTime = true
    @AppStorage(Sound.enabledKey) private var soundEnabled = true
    @AppStorage(AppLanguage.defaultsKey) private var language = AppLanguage.system.rawValue

    var body: some View {
        SettingsPane {
            Section {
                Picker(L("言語", "Language"), selection: $language) {
                    Text(L("システムに合わせる", "System")).tag(AppLanguage.system.rawValue)
                    Text("日本語").tag(AppLanguage.ja.rawValue)
                    Text("English").tag(AppLanguage.en.rawValue)
                }
                .onChange(of: language) { _, _ in
                    draft.refreshDisplay() // メニューバー表示を即時に更新
                    draft.onLanguageChange()
                }
                Toggle(L("通知音（作業・休憩の終わりに鳴らす）", "Sound (play when focus or break ends)"), isOn: $soundEnabled)
                Toggle(L("ログイン時に起動", "Launch at login"), isOn: $launchAtLogin)
                    .onChange(of: launchAtLogin) { _, enabled in
                        do {
                            if enabled { try SMAppService.mainApp.register() }
                            else { try SMAppService.mainApp.unregister() }
                        } catch {
                            launchAtLogin = SMAppService.mainApp.status == .enabled
                        }
                    }
            }
            Section(L("メニューバー", "Menu Bar")) {
                Toggle(L("終了時刻を表示（例: (~14:25)）", "Show end time (e.g. → 14:25)"), isOn: $showEndTime)
                    .onChange(of: showEndTime) { _, _ in draft.refreshDisplay() }
                Toggle(L("秒まで表示（オフにすると分単位になり、CPU 使用がさらに減ります）", "Show seconds (turn off for minutes only and even lower CPU use)"), isOn: $showSeconds)
                    .onChange(of: showSeconds) { _, _ in draft.refreshDisplay() } // タイマーの起床間隔を組み直す
            }
        }
        .onAppear { launchAtLogin = SMAppService.mainApp.status == .enabled }
    }
}

private struct TimerSettingsPane: View {
    @ObservedObject var draft: SettingsDraft
    @AppStorage(BreakCountdownController.noticeSecondsKey) private var noticeSeconds = 30
    @AppStorage(BreakCountdownController.countdownSecondsKey) private var countdownSeconds = 10

    var body: some View {
        SettingsPane {
            Section(L("時間", "Durations")) {
                NumberRow(label: L("作業", "Focus"), unit: L("分", "min"), value: $draft.value.focusMinutes, range: 1...180)
                NumberRow(label: L("短い休憩", "Short break"), unit: L("分", "min"), value: $draft.value.shortBreakMinutes, range: 1...60)
                NumberRow(label: L("長い休憩", "Long break"), unit: L("分", "min"), value: $draft.value.longBreakMinutes, range: 1...120)
                NumberRow(label: L("長い休憩の間隔", "Long break every"), unit: L("回ごと", "sessions"), value: $draft.value.longBreakInterval, range: 1...12)
                NumberRow(label: L("1日の目標", "Daily goal"), unit: L("回", "sessions"), value: $draft.value.dailyTarget, range: 1...30)
                plannedTotal
            }
            Section {
                Toggle(L("休憩が終わったら自動で次の作業を始める", "Start the next session automatically after a break"),
                       isOn: $draft.value.autoStartFocus)
            }
            Section {
                NumberRow(label: L("通知", "Notice"), unit: L("秒前", "s before"),
                          value: $noticeSeconds, range: BreakCountdownController.noticeRange)
                NumberRow(label: L("カウントダウン", "Countdown"), unit: L("秒前から", "s before"),
                          value: $countdownSeconds, range: BreakCountdownController.countdownRange)
            } header: {
                Text(L("休憩前のお知らせ", "Before a break"))
            } footer: {
                Text(L("通知は画面右上に、カウントダウンは画面中央に出ます。0 にするとオフです。",
                       "The notice appears at the top right, the countdown in the center. Set 0 to turn either off."))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .onChange(of: noticeSeconds) { _, _ in draft.refreshDisplay() } // 起床時刻を組み直す
            .onChange(of: countdownSeconds) { _, _ in draft.refreshDisplay() }
        }
        .onChange(of: draft.value) { _, value in draft.save(value) }
    }

    /// 今の設定で目標回数をこなすと何時間かかるか
    private var plannedTotal: some View {
        let plan = draft.value.plannedDay
        let total = plan.focus + plan.breaks
        return HStack(alignment: .firstTextBaseline) {
            Text(L("合計", "Total"))
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                Text(L("約 \(hm(total))（作業 \(hm(plan.focus)) ＋ 休憩 \(hm(plan.breaks))）",
                       "≈ \(hm(total)) (focus \(hm(plan.focus)) + breaks \(hm(plan.breaks)))"))
                // 開いたままでも時刻がずれないよう、1分ごとに描き直す
                TimelineView(.everyMinute) { context in
                    let end = formatTimeOfDay(context.date.addingTimeInterval(total), from: context.date)
                    Text(L("今から始めると \(end) ごろ終了", "Start now to finish around \(end)"))
                }
            }
            .monospacedDigit()
        }
        .font(.callout)
        .foregroundStyle(.secondary)
    }

    private func hm(_ interval: TimeInterval) -> String {
        let minutes = Int(interval / 60)
        return minutes >= 60 ? "\(minutes / 60)h\(String(format: "%02d", minutes % 60))m" : "\(minutes)m"
    }
}

private struct ShortcutSettingsPane: View {
    var body: some View {
        SettingsPane {
            Section {
                KeyboardShortcuts.Recorder(L("作業名を入力して開始", "Enter task and start"), name: .taskEntry)
                KeyboardShortcuts.Recorder(L("一時停止 / 再開", "Pause / Resume"), name: .togglePause)
                KeyboardShortcuts.Recorder(L("MTG 開始 / 終了", "Start / End meeting"), name: .toggleMeeting)
            }
        }
    }
}

/// AI ツール（MCP）・ターミナルとつなぐ
private struct AISettingsPane: View {
    @AppStorage(ControlHandler.allowAISkipBreakKey) private var allowAISkipBreak = false
    @State private var cliInstalled = AIIntegration.isCLIInstalled
    @State private var aiFeedback: String?

    var body: some View {
        SettingsPane {
            Section {
                Toggle(L("AI からの休憩スキップを許可", "Allow AI to skip breaks"), isOn: $allowAISkipBreak)
            } footer: {
                Text(L("AI ツールから状態の確認・作業の開始・MTG や終業時刻の登録・設定の変更ができます。AI が何かを変えると右上に通知が出ます。",
                       "AI tools can check status, start sessions, schedule meetings and the workday end, and change settings. You'll see a notice when they change something."))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Section(L("追加する", "Connect")) {
                LabeledContent(L("ターミナル", "Terminal")) {
                    Button(cliInstalled ? L("インストール済み", "Installed") : L("pomodolock をインストール", "Install pomodolock")) {
                        do {
                            try AIIntegration.installCLI()
                            cliInstalled = true
                            aiFeedback = L("~/.local/bin/pomodolock にインストールしました（PATH に ~/.local/bin が必要です）",
                                           "Installed to ~/.local/bin/pomodolock (~/.local/bin must be on your PATH)")
                        } catch {
                            aiFeedback = L("インストールできませんでした: ", "Could not install: ") + error.localizedDescription
                        }
                    }
                    .disabled(cliInstalled)
                }
                LabeledContent("Claude Code") {
                    Button(L("追加コマンドをコピー", "Copy command")) {
                        AIIntegration.copy(AIIntegration.claudeCodeCommand)
                        aiFeedback = L("コピーしました。ターミナルに貼り付けて実行してください", "Copied. Paste it into a terminal and run it")
                    }
                }
                LabeledContent("Codex") {
                    Button(L("追加コマンドをコピー", "Copy command")) {
                        AIIntegration.copy(AIIntegration.codexCommand)
                        aiFeedback = L("コピーしました。ターミナルに貼り付けて実行してください", "Copied. Paste it into a terminal and run it")
                    }
                }
                LabeledContent("Claude Desktop") {
                    Button(L("追加する", "Add")) {
                        do {
                            try AIIntegration.exportMCPB()
                            aiFeedback = L("ダウンロードに PomodoLock.mcpb を作って開きました。Claude Desktop の画面で「インストール」を押してください",
                                           "Created PomodoLock.mcpb in Downloads and opened it. Click Install in Claude Desktop")
                        } catch {
                            aiFeedback = L("作れませんでした: ", "Failed: ") + error.localizedDescription
                        }
                    }
                }
                LabeledContent(L("Cursor・VS Code など", "Cursor, VS Code, etc.")) {
                    Button(L("設定をコピー", "Copy config")) {
                        AIIntegration.copy(AIIntegration.genericConfig)
                        aiFeedback = L("コピーしました。各ツールの MCP 設定に貼り付けてください", "Copied. Paste it into the tool's MCP settings")
                    }
                }
                if let aiFeedback {
                    Text(aiFeedback).font(.callout).foregroundStyle(.secondary)
                }
            }
        }
        .onAppear {
            cliInstalled = AIIntegration.isCLIInstalled
            aiFeedback = nil
        }
    }
}

/// 数値を直接入力でき、ステッパーでも増減できる行
private struct NumberRow: View {
    let label: String
    let unit: String
    @Binding var value: Int
    let range: ClosedRange<Int>

    var body: some View {
        HStack {
            Text(label)
            Spacer()
            TextField("", value: clamped, format: .number)
                .multilineTextAlignment(.trailing)
                .frame(width: 52)
                .labelsHidden()
            Text(unit).foregroundStyle(.secondary)
            Stepper("", value: $value, in: range).labelsHidden()
        }
    }

    /// 範囲外の数字が入力されたら範囲内に収める
    private var clamped: Binding<Int> {
        Binding(get: { value }, set: { value = min(max($0, range.lowerBound), range.upperBound) })
    }
}
