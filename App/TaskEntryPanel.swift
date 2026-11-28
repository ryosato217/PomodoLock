import AppKit
import PomodoroCore
import SwiftUI

/// 作業名の入力欄。↑↓で履歴を選び、Enter で確定
struct TaskField: View {
    @Binding var text: String
    let suggestions: [String]
    let onSubmit: () -> Void
    @State private var selected: Int?

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            TextField(L("作業内容（任意）", "Task (optional)"), text: $text)
                .textFieldStyle(.roundedBorder)
                .font(.title3)
                .onSubmit(submit)
                .onKeyPress(.downArrow) { move(1); return .handled }
                .onKeyPress(.upArrow) { move(-1); return .handled }
                .onChange(of: text) { selected = nil }

            if !visible.isEmpty {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(visible.enumerated()), id: \.element) { i, item in
                        Text(item)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(i == selected ? Color.accentColor.opacity(0.35) : .clear)
                            .contentShape(Rectangle())
                            .onTapGesture {
                                text = item
                                onSubmit()
                            }
                    }
                }
                .font(.callout)
                .foregroundStyle(.secondary)
            }
        }
    }

    private var visible: [String] { suggestions.filter { $0 != text } }

    private func move(_ delta: Int) {
        guard !visible.isEmpty else { return }
        let next = (selected ?? -1) + delta
        selected = next < 0 ? nil : min(next, visible.count - 1)
    }

    private func submit() {
        if let selected, visible.indices.contains(selected) { text = visible[selected] }
        onSubmit()
    }
}

/// ショートカットで呼び出す入力パネル（どのアプリを使っていても前面に出る）
@MainActor
final class TaskEntryPanelController {
    private let model: AppModel
    private var panel: NSPanel?
    private var closeObserver: NSObjectProtocol?

    init(model: AppModel) { self.model = model }

    func show() {
        let old = panel
        release()
        old?.close()
        let panel = KeyPanel(contentRect: NSRect(x: 0, y: 0, width: 440, height: 10),
                             styleMask: [.titled, .closable, .fullSizeContentView],
                             backing: .buffered, defer: false)
        panel.titleVisibility = .hidden
        panel.titlebarAppearsTransparent = true
        panel.level = .floating
        panel.isReleasedWhenClosed = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.contentView = NSHostingView(rootView: TaskEntryView(model: model) { [weak panel] in
            panel?.close()
        })
        panel.setContentSize(panel.contentView!.fittingSize)
        panel.center()
        NSApp.activate(ignoringOtherApps: true)
        panel.makeKeyAndOrderFront(nil)
        self.panel = panel

        // 閉じたらビューごと解放する（開いていない間に毎秒の再描画が走らないように）
        closeObserver = NotificationCenter.default.addObserver(
            forName: NSWindow.willCloseNotification, object: panel, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.release() }
        }
    }

    private func release() {
        if let closeObserver { NotificationCenter.default.removeObserver(closeObserver) }
        closeObserver = nil
        panel?.contentView = nil
        panel = nil
    }
}

private final class KeyPanel: NSPanel {
    override var canBecomeKey: Bool { true }

    // Esc で閉じる
    override func cancelOperation(_ sender: Any?) { close() }
}

private struct TaskEntryView: View {
    @ObservedObject var model: AppModel
    let close: () -> Void
    @State private var task = ""
    @FocusState private var focused: Bool

    private var isFocusing: Bool { model.state.phase == .focus }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text(isFocusing ? L("作業名を変更", "Change Task") : L("作業を開始（\(model.settings.focusMinutes)分）", "Start Focus (\(model.settings.focusMinutes) min)"))
                    .font(.headline)
                Spacer()
                // 開始する前に、今から始めると何時に終わるかを確かめられるように
                if !isFocusing, let outlook = model.outlook() {
                    Text(outlookSummary(outlook, target: model.engine.dailyTarget))
                        .font(.callout)
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                }
            }
            if !isFocusing, let conflict = model.focusConflict() {
                Label(conflictWarning(conflict), systemImage: "exclamationmark.triangle.fill")
                    .font(.callout)
                    .foregroundStyle(.orange)
            }
            TaskField(text: $task, suggestions: model.log.suggestions(for: task), onSubmit: submit)
                .focused($focused)
            Text(isFocusing
                 ? L("Enter で変更 ・ Esc で閉じる ・ ↑↓ で履歴", "Enter to change · Esc to close · ↑↓ for history")
                 : L("Enter で開始 ・ Esc で閉じる ・ ↑↓ で履歴", "Enter to start · Esc to close · ↑↓ for history"))
                .font(.caption)
                .foregroundStyle(.tertiary)
        }
        .padding(20)
        .padding(.top, 8)
        .frame(width: 440)
        .onAppear {
            task = model.state.currentTask ?? ""
            focused = true
        }
    }

    private func finishText(_ finish: (remaining: Int, end: Date)) -> String {
        let time = formatTimeOfDay(finish.end)
        if finish.remaining == model.settings.dailyTarget {
            return L("目標\(finish.remaining)回 → \(time) ごろ終了", "\(finish.remaining) sessions → done ~\(time)")
        }
        return L("残り\(finish.remaining)回 → \(time) ごろ終了", "\(finish.remaining) left → done ~\(time)")
    }

    private func submit() {
        if isFocusing {
            model.setTask(task)
        } else if model.state.phase.isBreak {
            // 休憩中はオーバーレイで操作するのでここでは何もしない
        } else {
            model.startFocus(task: task)
        }
        close()
    }
}
