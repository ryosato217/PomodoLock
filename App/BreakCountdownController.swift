import AppKit
import SwiftUI

/// 作業の終わりが近づいたら知らせる。設定した秒数の前に右上へ通知を出し、
/// 終わる直前は画面中央で残り秒数を数える。どちらもクリックを邪魔しない
@MainActor
final class BreakCountdownController {
    static let noticeSecondsKey = "breakNoticeSeconds"
    static let countdownSecondsKey = "breakCountdownSeconds"
    static let noticeRange = 0...300
    static let countdownRange = 0...60

    /// 何秒前に通知を出すか（0 でオフ）
    static var noticeSeconds: Int { stored(noticeSecondsKey, default: 30, range: noticeRange) }
    /// 何秒前からカウントダウンするか（0 でオフ）
    static var countdownSeconds: Int { stored(countdownSecondsKey, default: 10, range: countdownRange) }

    private static func stored(_ key: String, default value: Int, range: ClosedRange<Int>) -> Int {
        let v = UserDefaults.standard.object(forKey: key) as? Int ?? value
        return min(max(v, range.lowerBound), range.upperBound)
    }

    private let model: AppModel
    private var noticePanel: NSPanel?
    private var noticeHideWork: DispatchWorkItem?
    private var countdownPanel: NSPanel?
    private var countdownHost: NSHostingView<CountdownView>?
    /// 通知を出した作業（終了時刻で見分ける）。同じ作業で二度出さない
    private var notifiedEndsAt: Date?

    init(model: AppModel) { self.model = model }

    func sync() {
        guard let remaining = model.engine.secondsUntilBreak(now: model.now), remaining > 0 else {
            hideNotice()
            hideCountdown()
            return
        }
        let seconds = Int(remaining.rounded(.up))
        if seconds <= Self.countdownSeconds {
            hideNotice()
            showCountdown(seconds)
            return
        }
        hideCountdown()
        if seconds <= Self.noticeSeconds, notifiedEndsAt != model.state.endsAt {
            notifiedEndsAt = model.state.endsAt
            showNotice(seconds)
        }
    }

    // MARK: - 通知（右上）

    private func showNotice(_ seconds: Int) {
        guard let screen = NSScreen.main else { return }
        hideNotice()
        let view = NSHostingView(rootView: BreakNoticeView(seconds: seconds))
        let size = view.fittingSize
        let panel = Self.makePanel(view, frame: NSRect(x: screen.visibleFrame.maxX - size.width - 16,
                                                       y: screen.visibleFrame.maxY - size.height - 12,
                                                       width: size.width, height: size.height))
        NSAnimationContext.runAnimationGroup { $0.duration = 0.2; panel.animator().alphaValue = 1 }
        noticePanel = panel
        Sound.play(.breakSoon)

        let work = DispatchWorkItem { [weak self] in self?.hideNotice() }
        noticeHideWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 6, execute: work)
    }

    private func hideNotice() {
        noticeHideWork?.cancel()
        noticeHideWork = nil
        guard let panel = noticePanel else { return }
        noticePanel = nil
        NSAnimationContext.runAnimationGroup { $0.duration = 0.3; panel.animator().alphaValue = 0 } completionHandler: {
            MainActor.assumeIsolated { panel.orderOut(nil) }
        }
    }

    // MARK: - カウントダウン（画面中央）

    private func showCountdown(_ seconds: Int) {
        if let host = countdownHost {
            host.rootView = CountdownView(seconds: seconds)
            return
        }
        guard let screen = NSScreen.main else { return }
        let host = NSHostingView(rootView: CountdownView(seconds: seconds))
        let size = host.fittingSize
        let panel = Self.makePanel(host, frame: NSRect(x: screen.frame.midX - size.width / 2,
                                                       y: screen.frame.midY - size.height / 2,
                                                       width: size.width, height: size.height))
        NSAnimationContext.runAnimationGroup { $0.duration = 0.2; panel.animator().alphaValue = 1 }
        countdownPanel = panel
        countdownHost = host
    }

    /// 休憩画面に切り替わるときに残らないよう、すぐ消す
    private func hideCountdown() {
        countdownPanel?.orderOut(nil)
        countdownPanel = nil
        countdownHost = nil
    }

    private static func makePanel(_ view: NSView, frame: NSRect) -> NSPanel {
        let panel = NSPanel(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel],
                            backing: .buffered, defer: false)
        panel.contentView = view
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.level = .statusBar
        panel.ignoresMouseEvents = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        panel.alphaValue = 0
        panel.orderFrontRegardless()
        return panel
    }
}

private struct BreakNoticeView: View {
    let seconds: Int

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "cup.and.saucer")
                .foregroundStyle(.orange)
            VStack(alignment: .leading, spacing: 2) {
                Text(L("あと \(seconds) 秒で休憩です", "Break in \(seconds) seconds"))
                    .font(.callout.weight(.semibold))
                Text(L("キリのいいところで手を止めましょう", "Time to wrap up"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .frame(width: 320, alignment: .leading)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

private struct CountdownView: View {
    let seconds: Int

    var body: some View {
        VStack(spacing: 2) {
            Text(L("休憩まで", "Break in"))
                .font(.headline)
                .foregroundStyle(.secondary)
            Text("\(seconds)")
                .font(.system(size: 88, weight: .bold, design: .rounded))
                .monospacedDigit()
        }
        .frame(width: 180, height: 180)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
    }
}
