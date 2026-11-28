import AppKit
import SwiftUI

/// 休憩中は全ディスプレイを暗転オーバーレイで覆って Mac の操作を止める。
/// 休憩が終わると、暗転が画面中央のカードへ縮んで通常の画面に戻る
@MainActor
final class BreakOverlayController {
    private enum Mode { case hidden, fullScreen, card }

    private let model: AppModel
    private var mode = Mode.hidden
    private var windows: [NSWindow] = []
    /// 時計を表示している（カードに変わる）ウィンドウ
    private var primary: NSWindow?
    private var observers: [NSObjectProtocol] = []
    /// ウィンドウを作ったときのディスプレイ構成。変わったときだけ作り直す
    private var screenFrames: [NSRect] = []

    private static let cardCornerRadius: CGFloat = 28

    init(model: AppModel) {
        self.model = model
        let center = NotificationCenter.default
        observers.append(center.addObserver(forName: NSApplication.didChangeScreenParametersNotification,
                                            object: nil, queue: .main) { [weak self] _ in
            // メニューバーや Dock を隠しただけでも届くので、ディスプレイ構成が変わったときだけ作り直す
            MainActor.assumeIsolated { self?.rebuildIfScreensChanged() }
        })
        // ⌘Tab などで他のアプリに切り替わったら、キー入力をすぐ取り戻す（全画面のときだけ）
        observers.append(NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.reassertIfFullScreen() }
        })
    }

    private var desiredMode: Mode {
        if model.celebrating || model.state.phase.isBreak { return .fullScreen }
        if model.state.phase == .awaitingFocus, !model.awaitingDismissed { return .card }
        return .hidden
    }

    /// 休憩中に ⌘Q などでアプリごと終了されないようにする
    var blocksTermination: Bool { mode == .fullScreen && model.state.phase.isBreak }

    func sync() {
        let target = desiredMode
        guard target != mode else { return }
        switch (mode, target) {
        case (.fullScreen, .card): shrinkToCard()
        case (_, .fullScreen): removeWindows(); showFullScreen()
        case (_, .card): removeWindows(); showCard()
        case (_, .hidden): fadeOutAndRemove()
        }
        mode = target
    }

    // MARK: - 全画面

    private func showFullScreen() {
        let screens = NSScreen.screens
        screenFrames = screens.map(\.frame)
        let main = NSScreen.main ?? screens.first
        for screen in screens {
            let isPrimary = screen == main
            let window = makeWindow(frame: screen.frame, isPrimary: isPrimary)
            window.level = .screenSaver
            window.orderFrontRegardless()
            if isPrimary {
                window.makeKey()
                primary = window
            }
            windows.append(window)
        }
        lock()
    }

    private func reassertIfFullScreen() {
        guard mode == .fullScreen else { return }
        DispatchQueue.main.async { [weak self] in
            guard let self, self.mode == .fullScreen else { return }
            self.windows.forEach { $0.orderFrontRegardless() }
            (self.primary ?? self.windows.first)?.makeKey()
        }
    }

    // MARK: - カード

    /// 暗転が中央のカードへ縮み、まわりは通常の画面に戻る
    private func shrinkToCard() {
        unlock()
        guard let primary, let screen = primary.screen ?? NSScreen.main else { return showCard() }

        let others = windows.filter { $0 !== primary }
        windows = [primary]
        primary.level = .statusBar
        applyCardMask(to: primary)
        // 全画面の間に握っていたキー入力を手放す。カードはクリックしたときだけキーになる
        primary.orderOut(nil)
        primary.orderFrontRegardless()

        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.75
            context.timingFunction = CAMediaTimingFunction(controlPoints: 0.2, 0.9, 0.15, 1)
            primary.animator().setFrame(cardFrame(on: screen), display: true)
            others.forEach { $0.animator().alphaValue = 0 }
        } completionHandler: {
            MainActor.assumeIsolated {
                others.forEach { $0.orderOut(nil) }
                primary.hasShadow = true
                primary.invalidateShadow()
            }
        }
    }

    /// 休憩を経ずにカードを出す（MTG 明け・起動時など）。少し小さい所からふわっと出す
    private func showCard() {
        guard let screen = NSScreen.main ?? NSScreen.screens.first else { return }
        screenFrames = NSScreen.screens.map(\.frame)
        let frame = cardFrame(on: screen)
        let window = makeWindow(frame: frame.insetBy(dx: 24, dy: 18), isPrimary: true)
        window.level = .statusBar
        window.alphaValue = 0
        window.hasShadow = true
        applyCardMask(to: window)
        window.orderFrontRegardless() // キー入力は奪わない（他のアプリで入力中の文字が流れ込まないように）
        primary = window
        windows = [window]

        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.45
            context.timingFunction = CAMediaTimingFunction(controlPoints: 0.2, 0.9, 0.15, 1)
            window.animator().setFrame(frame, display: true)
            window.animator().alphaValue = 1
        }
    }

    private func cardFrame(on screen: NSScreen) -> NSRect {
        var height: CGFloat = 440
        if model.state.currentTask != nil { height += 50 }
        if model.focusConflict() != nil { height += 40 }
        let size = NSSize(width: 640, height: height)
        let visible = screen.visibleFrame
        return NSRect(x: visible.midX - size.width / 2, y: visible.midY - size.height / 2,
                      width: size.width, height: size.height)
    }

    private func applyCardMask(to window: NSWindow) {
        (window.contentView as? NSVisualEffectView)?.maskImage = Self.roundedMask(radius: Self.cardCornerRadius)
    }

    // MARK: - 共通

    private func makeWindow(frame: NSRect, isPrimary: Bool) -> NSWindow {
        let window = OverlayWindow(frame: frame)
        let view = BreakOverlayView(model: model, isPrimary: isPrimary)
        window.contentView = Self.blurredContainer(for: NSHostingView(rootView: view))
        return window
    }

    private func fadeOutAndRemove() {
        let closing = windows
        windows.removeAll()
        primary = nil
        unlock()
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.25
            closing.forEach { $0.animator().alphaValue = 0 }
        } completionHandler: {
            MainActor.assumeIsolated { closing.forEach { $0.orderOut(nil) } }
        }
    }

    private func removeWindows() {
        windows.forEach { $0.orderOut(nil) }
        windows.removeAll()
        primary = nil
    }

    private func rebuildIfScreensChanged() {
        guard mode != .hidden, NSScreen.screens.map(\.frame) != screenFrames else { return }
        let current = mode
        removeWindows()
        mode = .hidden
        switch current {
        case .fullScreen: showFullScreen()
        case .card: showCard()
        case .hidden: break
        }
        mode = current
    }

    /// 背後の画面をぼかして、作業内容が読めないようにする
    private static func blurredContainer(for content: NSView) -> NSView {
        let blur = NSVisualEffectView()
        blur.material = .fullScreenUI
        blur.blendingMode = .behindWindow
        blur.state = .active
        blur.appearance = NSAppearance(named: .darkAqua)
        content.frame = blur.bounds
        content.autoresizingMask = [.width, .height]
        blur.addSubview(content)
        return blur
    }

    /// 角丸のマスク。伸縮しても角の半径が変わらないよう capInsets を指定する
    private static func roundedMask(radius: CGFloat) -> NSImage {
        let edge = radius * 2 + 1
        let image = NSImage(size: NSSize(width: edge, height: edge), flipped: false) { rect in
            NSColor.black.setFill()
            NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius).fill()
            return true
        }
        image.capInsets = NSEdgeInsets(top: radius, left: radius, bottom: radius, right: radius)
        image.resizingMode = .stretch
        return image
    }

    private func lock() {
        // macOS 14 以降は他アプリからの強制アクティブ化が拒否されることがある。
        // その場合でも、非アクティブ化パネルがキー入力を奪い、最前面で画面を覆い続ける
        NSApp.activate()
        // 強制終了（⌥⌘Esc）と再起動・シャットダウンはあえて塞がない。
        // アプリが固まったときに Mac を取り戻せなくなる事態を避けるため
        NSApp.presentationOptions = [
            .hideDock, .hideMenuBar,
            .disableProcessSwitching,
            .disableHideApplication, .disableAppleMenu,
        ]
    }

    private func unlock() {
        NSApp.presentationOptions = []
    }
}

/// アプリをアクティブにしなくてもキー入力を受けられるパネル（Spotlight と同じ方式）
final class OverlayWindow: NSPanel {
    init(frame: NSRect) {
        super.init(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel],
                   backing: .buffered, defer: false)
        isFloatingPanel = true
        hidesOnDeactivate = false
        setFrame(frame, display: true)
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        isReleasedWhenClosed = false
        animationBehavior = .none
    }

    // ボーダーレスでもキー入力（Enter での作業開始など）を受けられるようにする
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}
