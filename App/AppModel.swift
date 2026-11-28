import AppKit
import Combine
import PomodoLockControl
import PomodoroCore

/// アプリ全体の状態。TimerEngine を1秒ごとに進め、イベントを画面・音・記録へ配る
@MainActor
final class AppModel: ObservableObject {
    @Published private(set) var engine: TimerEngine
    @Published private(set) var log: SessionLog
    @Published private(set) var now = Date()

    /// 休憩終了後、「後で」を押してオーバーレイを閉じた状態
    @Published var awaitingDismissed = false

    /// 目標達成の全画面表示中
    @Published var celebrating = false

    var onChange: (() -> Void)?

    private var timer: Timer?

    private enum Key {
        static let settings = "settings"
        static let state = "state"
    }

    init() {
        let settings = Self.load(PomodoroSettings.self, key: Key.settings) ?? PomodoroSettings()
        let state = Self.load(TimerState.self, key: Key.state)
        engine = TimerEngine(settings: settings, state: state)
        log = Self.loadLog()
    }

    var settings: PomodoroSettings { engine.settings }
    var state: TimerState { engine.state }
    var remaining: TimeInterval { engine.remaining(now: now) }

    func start() {
        // タイマーはカウントダウン中だけ動かす。止まっている間に必要な再評価は通知で拾う
        let center = NSWorkspace.shared.notificationCenter
        center.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        DistributedNotificationCenter.default().addObserver(
            forName: .init("com.apple.screenIsUnlocked"), object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        // 日付が変わったら回数をリセットするため
        NotificationCenter.default.addObserver(forName: .NSCalendarDayChanged, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        tick()
    }

    /// 表示が次に変わる瞬間の直後に1回だけ起きるタイマーを組む。
    /// 1秒の繰り返しタイマーだと、起床の揺らぎで「切り上げた秒」が飛んだり止まったりする
    /// （休憩は時間切れのティックから始まるので、残り時間がちょうど整数秒付近に乗りやすい）。
    /// 待機中・一時停止中・手動 MTG 中はタイマー自体を止めて CPU を使わない
    /// 予定（MTG の開始・終業時刻）がある日は、待機中でもその時刻にだけ起きる
    private func updateTimer() {
        timer?.invalidate()
        timer = nil
        let current = Date()
        var delays: [TimeInterval] = []
        if let endsAt = state.endsAt {
            let remaining = endsAt.timeIntervalSince(current)
            let step: TimeInterval = needsSecondPrecision(remaining: remaining) ? 1 : 60
            delays.append(TimerEngine.secondsUntilDisplayChange(remaining: remaining, step: step))
            // 休憩前の通知を出す時刻にも起きる（分単位の表示中でも遅れないように）
            let notice = TimeInterval(BreakCountdownController.noticeSeconds)
            if state.phase == .focus, notice > 0, remaining > notice { delays.append(remaining - notice) }
        }
        if let scheduled = engine.nextScheduledTime(after: current) {
            delays.append(scheduled.timeIntervalSince(current))
        }
        guard let delay = delays.min().map({ $0 + 0.015 }) else { return }
        let timer = Timer(timeInterval: max(delay, 0.015), repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        timer.tolerance = 0.02 // 遅れる方向にしかずれないので、表示が先走ることはない
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    /// 秒単位で表示を更新する必要があるか。休憩画面と最後の1分は常に秒、メニューバーは設定次第
    private func needsSecondPrecision(remaining: TimeInterval) -> Bool {
        state.phase.isBreak || remaining <= 61 || StatusBarController.showSeconds
    }

    // MARK: - 操作

    func startFocus(task: String?) {
        engine.startFocus(task: task, now: Date())
        if let task { log.remember(task: task) }
        awaitingDismissed = false
        celebrating = false
        commit()
    }

    /// 今日の見通し（MTG と終業時刻を踏まえる）
    struct Outlook {
        /// 目標まであと何回か（実行中の作業も含む）
        var remainingToTarget: Int
        /// 目標まで続けたときに終わる時刻。終業時刻までに届かなければ nil
        var targetFinish: Date?
        /// 終業時刻までにあと何回できるか（終業時刻を決めていなければ nil）
        var capacity: Int?
        var workdayEnd: Date?
    }

    /// 今から目標回数まで続けたときの見通し。目標に届いている・今日を終えているなら nil
    func outlook(now: Date = Date()) -> Outlook? {
        guard state.phase != .dayEnded else { return nil }
        let completed = engine.completedCount(asOf: now)
        let remaining = engine.dailyTarget - completed
        guard remaining > 0 else { return nil }
        let toTarget = engine.projection(now: now, limit: remaining)
        let capacity = state.workdayEnd == nil ? nil : engine.projection(now: now, limit: nil).sessions
        return Outlook(remainingToTarget: remaining,
                       targetFinish: toTarget.reachesLimit ? toTarget.finish : nil,
                       capacity: capacity, workdayEnd: state.workdayEnd)
    }

    /// 今から作業を始めると予定にぶつかるか
    func focusConflict() -> FocusConflict? {
        engine.focusConflict(now: Date())
    }

    // MARK: - 今日の予定

    func addMeeting(start: Date, end: Date, title: String?) throws {
        try engine.addMeeting(start: start, end: end, title: title, now: Date())
        commit()
        tick() // 今まさに始まっている予定ならすぐ MTG に入る
    }

    func removeMeeting(id: UUID) {
        engine.removeMeeting(id: id, now: Date())
        commit()
    }

    func setWorkdayEnd(_ end: Date?) {
        engine.setWorkdayEnd(end, now: Date())
        commit()
        tick()
    }

    func setTargetOverride(_ target: Int?) {
        engine.setTargetOverride(target, now: Date())
        commit()
    }

    /// 休憩明けに、今の作業名（空なら空のまま）で次の作業を始める
    func startNextFocus() {
        startFocus(task: state.currentTask)
    }

    func startMeeting(minutes: Int?) {
        engine.startMeeting(minutes: minutes, now: Date())
        commit()
    }

    func endMeeting() {
        engine.endMeeting()
        awaitingDismissed = false
        commit()
    }

    func toggleMeeting() {
        state.phase == .meeting ? endMeeting() : startMeeting(minutes: nil)
    }

    func setTask(_ task: String?) {
        engine.setTask(task)
        if let task { log.remember(task: task) }
        commit()
    }

    func togglePause() {
        state.isPaused ? engine.resume(now: Date()) : engine.pause(now: Date())
        commit()
    }

    func abortFocus() {
        engine.abortFocus()
        commit()
    }

    func skipBreak() {
        engine.skipBreak(now: Date())
        Sound.play(.breakEnd)
        commit()
    }

    /// 目標達成画面を閉じて、そのまま休憩へ
    func dismissCelebration() {
        celebrating = false
        commit()
    }

    func dismissAwaiting() {
        awaitingDismissed = true
        commit()
    }

    func endDay() {
        engine.endDay()
        celebrating = false
        commit()
    }

    func resetDay() {
        engine.resetDay(now: Date())
        awaitingDismissed = false
        celebrating = false
        commit()
    }

    func updateSettings(_ settings: PomodoroSettings) {
        engine.settings = settings
        Self.save(settings, key: Key.settings)
        commit()
    }

    /// 表示に関わる設定（UserDefaults）を変えたあと、画面に反映する
    func refreshDisplay() {
        commit()
    }

    // MARK: - private

    private func tick() {
        now = Date()
        let events = engine.tick(now: now)
        for event in events {
            switch event {
            case let .focusCompleted(task, startedAt, endedAt):
                log.append(SessionRecord(task: task, startedAt: startedAt, endedAt: endedAt))
                saveLog()
            case .breakStarted:
                Sound.play(.focusEnd)
            case .breakEnded:
                awaitingDismissed = false
                Sound.play(.breakEnd)
            case .meetingEnded:
                awaitingDismissed = false
                Sound.play(.breakEnd)
            case .targetReached:
                celebrating = true
            case .focusAutoStarted:
                awaitingDismissed = false
            case .meetingStarted:
                celebrating = false
                Sound.play(.breakEnd)
            case .workdayEnded:
                celebrating = false
                Sound.play(.breakEnd)
            case .dayRolledOver:
                awaitingDismissed = false
            }
        }
        if !events.isEmpty { persistState() }
        updateTimer()
        onChange?()
    }

    private func commit() {
        now = Date()
        persistState()
        updateTimer()
        onChange?()
    }

    private func persistState() { Self.save(engine.state, key: Key.state) }

    private static func load<T: Decodable>(_ type: T.Type, key: String) -> T? {
        guard let data = UserDefaults.standard.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(type, from: data)
    }

    private static func save<T: Encodable>(_ value: T, key: String) {
        guard let data = try? JSONEncoder().encode(value) else { return }
        UserDefaults.standard.set(data, forKey: key)
    }

    /// データの置き場所（開発用ビルドは本番と別のフォルダ）
    static var supportDirectory: URL {
        let dir = ControlPaths.supportDirectory(bundleID: Bundle.main.bundleIdentifier ?? ControlPaths.defaultBundleID)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    private static var logURL: URL { supportDirectory.appendingPathComponent("sessions.json") }

    private static func loadLog() -> SessionLog {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let data = try? Data(contentsOf: logURL),
              let log = try? decoder.decode(SessionLog.self, from: data) else { return SessionLog() }
        return log
    }

    private func saveLog() {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted]
        guard let data = try? encoder.encode(log) else { return }
        try? data.write(to: Self.logURL, options: .atomic)
    }
}

enum Sound {
    enum Kind { case focusEnd, breakEnd, breakSoon }

    static let enabledKey = "soundEnabled"

    static var isEnabled: Bool {
        UserDefaults.standard.object(forKey: enabledKey) as? Bool ?? true
    }

    static func play(_ kind: Kind) {
        guard isEnabled else { return }
        let name = switch kind {
        case .focusEnd: "Glass"
        case .breakEnd: "Hero"
        case .breakSoon: "Tink"
        }
        NSSound(named: name)?.play()
    }
}

/// 時刻を 24 時間表記の HH:mm で。日付をまたぐときは「翌」を付ける
func formatTimeOfDay(_ date: Date, from now: Date = Date()) -> String {
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "en_US_POSIX")
    formatter.dateFormat = "HH:mm"
    let time = formatter.string(from: date)
    return Calendar.current.isDate(date, inSameDayAs: now) ? time : L("翌", "next day ") + time
}

func formatClock(_ interval: TimeInterval) -> String {
    let total = Int(interval.rounded(.up))
    return String(format: "%02d:%02d", total / 60, total % 60)
}
