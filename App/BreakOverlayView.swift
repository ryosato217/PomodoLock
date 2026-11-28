import PomodoroCore
import SwiftUI

struct BreakOverlayView: View {
    @ObservedObject var model: AppModel
    let isPrimary: Bool

    /// 休憩明けは全画面ではなく、中央のカードとして表示する
    private var isCard: Bool { model.state.phase == .awaitingFocus && !model.celebrating }

    var body: some View {
        ZStack {
            Color.black.opacity(0.7).ignoresSafeArea()
            if isPrimary {
                content
                    .frame(maxWidth: 560)
                    .padding(40)
                    .transition(.opacity.combined(with: .scale(scale: 0.96)))
                    .id(contentID)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: isCard ? 28 : 0, style: .continuous))
        .overlay {
            if isCard { CardGlow() }
        }
        .animation(.easeOut(duration: 0.45), value: contentID)
        .environment(\.colorScheme, .dark)
    }

    /// 中身が切り替わる単位。変わったときだけクロスフェードさせる（毎秒の更新では動かさない）
    private var contentID: String {
        model.celebrating ? "celebration" : model.state.phase.rawValue
    }

    @ViewBuilder
    private var content: some View {
        if model.celebrating {
            TargetReachedContent(model: model)
        } else {
            phaseContent
        }
    }

    @ViewBuilder
    private var phaseContent: some View {
        switch model.state.phase {
        case .shortBreak, .longBreak:
            BreakContent(model: model)
        case .awaitingFocus:
            AwaitingFocusContent(model: model)
        default:
            EmptyView()
        }
    }
}

private struct ProgressLine: View {
    @ObservedObject var model: AppModel

    var body: some View {
        let done = model.state.completedToday
        let target = model.engine.dailyTarget
        VStack(spacing: 6) {
            Text(progressText(done: done, target: target))
                .font(.title3)
                .foregroundStyle(done >= target ? Color.yellow : .secondary)
            HStack(spacing: 6) {
                ForEach(0..<max(target, done), id: \.self) { i in
                    Circle()
                        // 目標を超えた分は金色で表示
                        .fill(i >= done ? Color.white.opacity(0.2) : i >= target ? Color.yellow : Color.red)
                        .frame(width: 10, height: 10)
                }
            }
        }
    }

    private func progressText(done: Int, target: Int) -> String {
        if done > target { return L("今日 \(done) / \(target)  目標達成・+\(done - target) 回延長中", "Today \(done) / \(target)  Goal reached · +\(done - target) extra") }
        if done == target { return L("今日 \(done) / \(target)  目標達成", "Today \(done) / \(target)  Goal reached") }
        return L("今日 \(done) / \(target)", "Today \(done) / \(target)")
    }
}

// MARK: - 休憩中

private struct BreakContent: View {
    @ObservedObject var model: AppModel
    @State private var confirming = false
    @State private var confirmEnabled = false

    var body: some View {
        VStack(spacing: 28) {
            Text(model.state.phase == .longBreak ? L("長い休憩", "Long Break") : L("休憩", "Break"))
                .font(.system(size: 28, weight: .semibold))
                .foregroundStyle(.green)

            Text(formatClock(model.remaining))
                .font(.system(size: 120, weight: .thin, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(.white)

            Text(L("画面から離れて、目と体を休めましょう", "Step away from the screen and rest your eyes and body"))
                .foregroundStyle(.secondary)

            ProgressLine(model: model)

            if model.state.isPaused {
                Button(L("休憩を再開", "Resume Break")) { model.togglePause() }
            }

            skipArea.padding(.top, 20)
        }
    }

    @ViewBuilder
    private var skipArea: some View {
        if confirming {
            VStack(spacing: 14) {
                Text(L("本当に休憩を終了しますか？", "Really end your break?"))
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(.white)
                HStack(spacing: 16) {
                    Button(L("休憩を続ける", "Keep Resting")) { confirming = false }
                        .keyboardShortcut(.cancelAction)
                        .controlSize(.large)
                    // 連打・Enter で誤って終了しないよう、少し待ってから押せるようにする
                    Button(L("休憩を終了する", "End Break")) { model.skipBreak() }
                        .controlSize(.large)
                        .disabled(!confirmEnabled)
                }
            }
            .task {
                confirmEnabled = false
                try? await Task.sleep(for: .seconds(1.5))
                confirmEnabled = true
            }
        } else {
            Button(L("休憩をスキップ…", "Skip Break…")) { confirming = true }
                .buttonStyle(.borderless)
                .foregroundStyle(.secondary)
        }
    }
}

// MARK: - 休憩明け

private struct AwaitingFocusContent: View {
    @ObservedObject var model: AppModel

    var body: some View {
        VStack(spacing: 24) {
            let reached = model.engine.isTargetReached
            Text(reached ? L("今日の目標は達成済み", "Today's goal reached") : L("開始待ち", "Ready"))
                .font(.system(size: 28, weight: .semibold))
                .foregroundStyle(reached ? .yellow : .orange)
            Text(reached ? L("さらに続けますか？", "Keep going?") : L("次の作業を始めますか？", "Start the next session?"))
                .font(.system(size: 40, weight: .light))
                .foregroundStyle(.white)

            ProgressLine(model: model)

            if let conflict = model.focusConflict() {
                Label(conflictWarning(conflict), systemImage: "exclamationmark.triangle.fill")
                    .font(.callout)
                    .foregroundStyle(.orange)
                    .multilineTextAlignment(.center)
            }

            if let task = model.state.currentTask {
                HStack(spacing: 10) {
                    Text(L("作業: \(task)", "Task: \(task)")).foregroundStyle(.white)
                    Button(L("クリア", "Clear")) { model.setTask(nil) }
                        .buttonStyle(.borderless)
                        .foregroundStyle(.secondary)
                }
                .font(.title3)
            }

            Button {
                model.startNextFocus()
            } label: {
                Text(model.engine.isTargetReached
                     ? L("延長して続ける（\(model.settings.focusMinutes)分）", "Keep Going (\(model.settings.focusMinutes) min)")
                     : L("作業を開始（\(model.settings.focusMinutes)分）", "Start Focus (\(model.settings.focusMinutes) min)"))
                    .frame(minWidth: 200)
            }
            .keyboardShortcut(.defaultAction)
            .controlSize(.large)

            HStack(spacing: 24) {
                Button(L("後で", "Later")) { model.dismissAwaiting() }
                Button(L("今日はここまで", "Done for Today")) { model.endDay() }
            }
            .buttonStyle(.borderless)
            .foregroundStyle(.secondary)
        }
    }
}

// MARK: - 目標達成

private struct TargetReachedContent: View {
    @ObservedObject var model: AppModel

    private var focusMinutesToday: Int {
        let today = Calendar.current.startOfDay(for: Date())
        let seconds = model.log.records
            .filter { $0.endedAt >= today }
            .reduce(0) { $0 + $1.endedAt.timeIntervalSince($1.startedAt) }
        return Int(seconds / 60)
    }

    var body: some View {
        VStack(spacing: 28) {
            Image(systemName: "checkmark.seal.fill")
                .font(.system(size: 96))
                .foregroundStyle(.yellow)

            Text(L("今日の目標を達成しました", "You reached today's goal"))
                .font(.system(size: 44, weight: .semibold))
                .foregroundStyle(.white)

            Text(L("\(model.state.completedToday) 回・集中 \(focusMinutesToday / 60) 時間 \(focusMinutesToday % 60) 分", "\(model.state.completedToday) sessions · \(focusMinutesToday / 60)h \(focusMinutesToday % 60)m focused"))
                .font(.title2)
                .foregroundStyle(.secondary)

            ProgressLine(model: model)

            VStack(spacing: 14) {
                Button {
                    model.endDay()
                } label: {
                    Text(L("今日はここまで", "Done for Today")).frame(minWidth: 220)
                }
                .keyboardShortcut(.defaultAction)
                .controlSize(.large)

                Button {
                    model.dismissCelebration()
                } label: {
                    Text(L("休憩してから、さらに続ける", "Take a Break, Then Keep Going")).frame(minWidth: 220)
                }
                .controlSize(.large)
            }
            .padding(.top, 12)

            Text(L("続ける場合も、この後の休憩はいつも通り取ります", "If you keep going, you still take the usual break first"))
                .font(.callout)
                .foregroundStyle(.tertiary)
        }
    }
}

// MARK: - 休憩明けカードの縁取り

/// 休憩明けに気づけるよう、カードの縁を数回だけ明滅させる。
/// 無限に繰り返すと毎フレーム描画が走るので、回数を区切って止める
private struct CardGlow: View {
    @State private var lit = false

    var body: some View {
        RoundedRectangle(cornerRadius: 28, style: .continuous)
            .strokeBorder(Color.orange.opacity(lit ? 0.95 : 0.25), lineWidth: lit ? 3 : 1.5)
            .onAppear {
                withAnimation(.easeInOut(duration: 0.7).repeatCount(5, autoreverses: true).delay(0.5)) {
                    lit = true
                }
            }
    }
}
