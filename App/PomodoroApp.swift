import AppKit
import KeyboardShortcuts
import PomodoLockControl
import PomodoroCore
import SwiftUI

extension KeyboardShortcuts.Name {
    /// 作業名を入力して開始（作業中なら作業名の変更）
    static let taskEntry = Self("taskEntry", default: .init(.p, modifiers: [.option, .command]))
    static let togglePause = Self("togglePause")
    static let toggleMeeting = Self("toggleMeeting", default: .init(.m, modifiers: [.control, .option, .command]))
}

@main
struct PomodoLockApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate

    var body: some Scene {
        // 画面はすべて AppKit 側で管理する（メニューバー常駐アプリのため）
        Settings { EmptyView() }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let model = AppModel()
    private var statusBar: StatusBarController!
    private var overlay: BreakOverlayController!
    private var countdown: BreakCountdownController!
    private var taskPanel: TaskEntryPanelController!
    private var settingsWindow: NSWindow?
    /// 設定画面で編集中の設定。ほかから設定が変わったら最新の値に差し替える
    private var settingsDraft: SettingsDraft?
    private let toast = ToastController()
    private var controlServer: ControlServer?
    private var scheduleWindow: NSWindow?
    private var scheduleCloseObserver: NSObjectProtocol?

    func applicationDidFinishLaunching(_ notification: Notification) {
        overlay = BreakOverlayController(model: model)
        countdown = BreakCountdownController(model: model)
        taskPanel = TaskEntryPanelController(model: model)
        statusBar = StatusBarController(model: model, actions: .init(
            showTaskEntry: { [weak self] in self?.taskPanel.show() },
            showSchedule: { [weak self] in self?.openSchedule() },
            showSettings: { [weak self] in self?.openSettings() }
        ))

        model.onChange = { [weak self] in
            self?.statusBar.refresh()
            self?.overlay.sync()
            self?.countdown.sync()
            self?.syncSettingsWindow()
        }

        KeyboardShortcuts.onKeyUp(for: .taskEntry) { [weak self] in self?.taskPanel.show() }
        KeyboardShortcuts.onKeyUp(for: .togglePause) { [weak self] in
            guard let self, self.model.state.phase.isRunning else { return }
            self.model.togglePause()
        }

        KeyboardShortcuts.onKeyUp(for: .toggleMeeting) { [weak self] in self?.model.toggleMeeting() }

        model.start()
        startControlServer()
    }

    /// CLI・MCP サーバー（AI ツール）からの操作を受け付ける
    private func startControlServer() {
        let bundleID = Bundle.main.bundleIdentifier ?? ControlPaths.defaultBundleID
        let handler = ControlHandler(model: model) { [weak self] message in self?.toast.show(message) }
        let server = ControlServer(socketURL: ControlPaths.socketURL(bundleID: bundleID)) { handler.handle($0) }
        server.start()
        controlServer = server
    }

    func applicationWillTerminate(_ notification: Notification) {
        controlServer?.stop()
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        overlay?.blocksTermination == true ? .terminateCancel : .terminateNow
    }

    /// 今日の予定。AppModel を監視するので、閉じたら破棄する（開いていない間に毎秒描き直さないように）
    private func openSchedule() {
        if scheduleWindow == nil {
            let window = NSWindow(contentViewController: NSHostingController(rootView: ScheduleView(model: model)))
            window.title = L("今日の予定", "Today's Schedule")
            window.styleMask = [.titled, .closable]
            window.isReleasedWhenClosed = false
            window.center()
            scheduleCloseObserver = NotificationCenter.default.addObserver(
                forName: NSWindow.willCloseNotification, object: window, queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated {
                    guard let self else { return }
                    if let observer = self.scheduleCloseObserver { NotificationCenter.default.removeObserver(observer) }
                    self.scheduleCloseObserver = nil
                    self.scheduleWindow?.contentViewController = nil
                    self.scheduleWindow = nil
                }
            }
            scheduleWindow = window
        }
        NSApp.activate(ignoringOtherApps: true)
        scheduleWindow?.makeKeyAndOrderFront(nil)
    }

    private func openSettings() {
        if let draft = settingsDraft, draft.value != model.settings { draft.value = model.settings }
        if settingsWindow == nil {
            let draft = SettingsDraft(model.settings, save: { [weak self] value in
                guard let self, value != self.model.settings else { return }
                self.model.updateSettings(value)
            }, refreshDisplay: { [weak self] in self?.model.refreshDisplay() })
            let tabs = SettingsTabController(draft: draft)
            let window = NSWindow(contentViewController: tabs)
            window.styleMask = [.titled, .closable]
            window.isReleasedWhenClosed = false
            window.toolbarStyle = .preference
            tabs.relabel()
            tabs.fitWindow(to: tabs.tabViewItems[tabs.selectedTabViewItemIndex])
            window.center()
            settingsDraft = draft
            settingsWindow = window
        }
        NSApp.activate(ignoringOtherApps: true)
        settingsWindow?.makeKeyAndOrderFront(nil)
    }

    /// 設定画面を開いたまま AI・コマンド・メニューから設定が変わったら、画面の値を最新にする。
    /// 古い値のまま残すと、画面で別の項目を触ったときに古い値で上書きしてしまう
    private func syncSettingsWindow() {
        guard let draft = settingsDraft, draft.value != model.settings else { return }
        draft.value = model.settings
    }
}
