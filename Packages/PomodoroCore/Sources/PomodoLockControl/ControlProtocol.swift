import Foundation

/// アプリに頼める操作。MCP のツール名・CLI のサブコマンドと 1 対 1 で対応する
public enum ControlCommand: String, Codable, CaseIterable, Sendable {
    case getStatus = "get_status"
    case getPlan = "get_plan"
    case startFocus = "start_focus"
    case pause
    case resume
    case abortFocus = "abort_focus"
    case setTask = "set_task"
    case addMeeting = "add_meeting"
    case removeMeeting = "remove_meeting"
    case clearMeetings = "clear_meetings"
    case startMeeting = "start_meeting"
    case endMeeting = "end_meeting"
    case setWorkdayEnd = "set_workday_end"
    case setTodayTarget = "set_today_target"
    case endDay = "end_day"
    case resetDay = "reset_day"
    case getSettings = "get_settings"
    case updateSettings = "update_settings"
    case skipBreak = "skip_break"

    /// 状態を変えない（読むだけ）
    public var isReadOnly: Bool { [.getStatus, .getPlan, .getSettings].contains(self) }
}

/// リクエストで受け付ける値の範囲。アプリ側の PomodoroSettings と同じ値にする
public enum ControlLimits {
    public static let dailyTarget = 1...30
    public static let meetingMinutes = 1...(24 * 60)
}

public struct ControlRequest: Codable, Equatable, Sendable {
    public var command: ControlCommand
    public var task: String?
    public var minutes: Int?
    public var start: Date?
    public var end: Date?
    public var title: String?
    public var id: UUID?
    /// set_workday_end の時刻
    public var time: Date?
    /// set_today_target の回数
    public var target: Int?
    /// set_workday_end / set_today_target を解除する
    public var clear: Bool?
    public var settings: SettingsValues?
    /// 呼び出し元（"cli" / "mcp"）。アプリの通知に使う
    public var client: String?

    public init(_ command: ControlCommand, client: String? = nil) {
        self.command = command
        self.client = client
    }
}

/// 設定値。update_settings では指定した項目だけ変える
public struct SettingsValues: Codable, Equatable, Sendable {
    public var focusMinutes: Int?
    public var shortBreakMinutes: Int?
    public var longBreakMinutes: Int?
    public var longBreakInterval: Int?
    public var dailyTarget: Int?
    public var autoStartFocus: Bool?
    public var soundEnabled: Bool?
    public var showEndTime: Bool?
    public var showSeconds: Bool?
    /// "system" / "ja" / "en"
    public var language: String?
    /// AI（CLI・MCP）からの休憩スキップを許可する
    public var allowAISkipBreak: Bool?

    public init() {}

    public var isEmpty: Bool { self == SettingsValues() }
}

public struct ControlResponse: Codable, Equatable, Sendable {
    public var ok: Bool
    /// 結果の説明（人にも AI にも読める一文）
    public var message: String?
    public var error: String?
    public var status: StatusSnapshot?
    public var plan: [PlanEntry]?
    public var settings: SettingsValues?

    public init(ok: Bool, message: String? = nil, error: String? = nil) {
        self.ok = ok
        self.message = message
        self.error = error
    }

    public static func failure(_ error: String) -> ControlResponse { ControlResponse(ok: false, error: error) }
}

public struct StatusSnapshot: Codable, Equatable, Sendable {
    /// idle / focus / shortBreak / longBreak / awaitingFocus / meeting / dayEnded
    public var phase: String
    public var paused: Bool
    public var remainingSeconds: Int?
    public var endsAt: Date?
    public var task: String?
    public var completedToday: Int
    public var dailyTarget: Int
    public var dailyTargetIsTodayOnly: Bool
    public var meetings: [MeetingEntry]
    public var workdayEnd: Date?
    /// 目標まで続けたときに終わる時刻（終業時刻までに届かなければ nil）
    public var targetFinish: Date?
    /// 終業時刻までにあと何回できるか
    public var sessionsLeftToday: Int?
    /// 今から作業を始めると予定にぶつかるときの注意
    public var focusWarning: String?
    public var now: Date

    public init(phase: String, paused: Bool, remainingSeconds: Int?, endsAt: Date?, task: String?,
                completedToday: Int, dailyTarget: Int, dailyTargetIsTodayOnly: Bool, meetings: [MeetingEntry],
                workdayEnd: Date?, targetFinish: Date?, sessionsLeftToday: Int?, focusWarning: String?, now: Date) {
        self.phase = phase
        self.paused = paused
        self.remainingSeconds = remainingSeconds
        self.endsAt = endsAt
        self.task = task
        self.completedToday = completedToday
        self.dailyTarget = dailyTarget
        self.dailyTargetIsTodayOnly = dailyTargetIsTodayOnly
        self.meetings = meetings
        self.workdayEnd = workdayEnd
        self.targetFinish = targetFinish
        self.sessionsLeftToday = sessionsLeftToday
        self.focusWarning = focusWarning
        self.now = now
    }
}

public struct MeetingEntry: Codable, Equatable, Sendable {
    public var id: UUID
    public var start: Date
    public var end: Date
    public var title: String?
    /// 開始時刻を過ぎて MTG モードに入った
    public var started: Bool

    public init(id: UUID, start: Date, end: Date, title: String?, started: Bool) {
        self.id = id
        self.start = start
        self.end = end
        self.title = title
        self.started = started
    }
}

public struct PlanEntry: Codable, Equatable, Sendable {
    /// focus / rest / meeting
    public var kind: String
    public var start: Date
    public var end: Date
    public var title: String?

    public init(kind: String, start: Date, end: Date, title: String?) {
        self.kind = kind
        self.start = start
        self.end = end
        self.title = title
    }
}

/// やり取りする JSON の形式。日時はローカルのタイムゾーン付き ISO 8601（例: 2026-10-06T13:00:00+09:00）
public enum ControlJSON {
    public static let encoder = makeEncoder(pretty: false)
    /// 人や AI が読むための整形版
    public static let prettyEncoder = makeEncoder(pretty: true)

    private static func makeEncoder(pretty: Bool) -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = pretty ? [.sortedKeys, .prettyPrinted, .withoutEscapingSlashes] : [.sortedKeys]
        encoder.dateEncodingStrategy = .custom { date, encoder in
            var container = encoder.singleValueContainer()
            try container.encode(formatDate(date))
        }
        return encoder
    }

    public static let decoder: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let container = try decoder.singleValueContainer()
            let text = try container.decode(String.self)
            guard let date = parseDate(text) else {
                throw DecodingError.dataCorruptedError(in: container, debugDescription: "日時の形式が不正です: \(text)")
            }
            return date
        }
        return decoder
    }()

    public static func formatDate(_ date: Date) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.timeZone = .current
        return formatter.string(from: date)
    }

    static func parseDate(_ text: String) -> Date? {
        let formatter = ISO8601DateFormatter()
        if let date = formatter.date(from: text) { return date }
        formatter.formatOptions.insert(.withFractionalSeconds)
        return formatter.date(from: text)
    }
}
