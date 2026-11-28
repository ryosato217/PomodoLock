import Foundation

/// MCP（Model Context Protocol）サーバー。標準入出力で 1 行 1 メッセージの JSON-RPC を受け、
/// ツールの呼び出しをアプリへのリクエストに変換する。外部の SDK には頼らない最小実装
public final class MCPServer {
    public typealias Send = (ControlRequest) throws -> ControlResponse

    private let send: Send
    private let version: String
    private let now: () -> Date

    static let supportedProtocolVersions = ["2025-11-25", "2025-06-18", "2025-03-26", "2024-11-05"]

    static let instructions = """
    PomodoLock is a Pomodoro timer for macOS that locks the screen during breaks.
    Call get_status first to see the current phase, today's progress, meetings and workday end before changing anything.
    Times accept "HH:mm" (today, local time) or ISO 8601. Breaks are intentional: skip_break only works if the user allowed it in the app.
    """

    public init(version: String, now: @escaping () -> Date = Date.init, send: @escaping Send) {
        self.version = version
        self.now = now
        self.send = send
    }

    /// 標準入力が閉じるまで処理を続ける
    public func run() {
        while let line = readLine(strippingNewline: true) {
            guard !line.isEmpty, let reply = handle(Data(line.utf8)) else { continue }
            FileHandle.standardOutput.write(reply)
            FileHandle.standardOutput.write(Data([0x0A]))
        }
    }

    /// 1 メッセージを処理し、返すべき応答を返す（通知なら nil）
    public func handle(_ data: Data) -> Data? {
        guard let message = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return encode(["jsonrpc": "2.0", "id": NSNull(), "error": ["code": -32700, "message": "Parse error"]])
        }
        guard let id = message["id"] else { return nil } // 通知には応答しない
        let method = message["method"] as? String ?? ""
        let params = message["params"] as? [String: Any] ?? [:]

        let result: [String: Any]
        switch method {
        case "initialize":
            let requested = params["protocolVersion"] as? String ?? ""
            let version = Self.supportedProtocolVersions.contains(requested) ? requested : Self.supportedProtocolVersions[0]
            result = [
                "protocolVersion": version,
                "capabilities": ["tools": ["listChanged": false]],
                "serverInfo": ["name": "pomodolock", "version": self.version],
                "instructions": Self.instructions,
            ]
        case "ping":
            result = [:]
        case "tools/list":
            result = ["tools": MCPTools.definitions]
        case "tools/call":
            result = callTool(name: params["name"] as? String ?? "", arguments: params["arguments"] as? [String: Any] ?? [:])
        default:
            return encode(["jsonrpc": "2.0", "id": id, "error": ["code": -32601, "message": "Method not found: \(method)"]])
        }
        return encode(["jsonrpc": "2.0", "id": id, "result": result])
    }

    private func callTool(name: String, arguments: [String: Any]) -> [String: Any] {
        let request: ControlRequest
        do {
            request = try MCPTools.request(for: name, arguments: arguments, now: now())
        } catch {
            return toolResult(text: "\(error)", isError: true)
        }
        do {
            let response = try send(request)
            return toolResult(text: Self.describe(response), isError: !response.ok)
        } catch {
            return toolResult(text: "\(error)", isError: true)
        }
    }

    private func toolResult(text: String, isError: Bool) -> [String: Any] {
        ["content": [["type": "text", "text": text]], "isError": isError]
    }

    /// AI に返す本文。一文の要約と、状態の JSON
    static func describe(_ response: ControlResponse) -> String {
        var lines: [String] = []
        if let error = response.error { lines.append("Error: \(error)") }
        if let message = response.message { lines.append(message) }
        if let json = try? ControlJSON.prettyEncoder.encode(response), let text = String(data: json, encoding: .utf8) {
            lines.append(text)
        }
        return lines.joined(separator: "\n\n")
    }

    private func encode(_ object: [String: Any]) -> Data? {
        try? JSONSerialization.data(withJSONObject: object, options: [.sortedKeys, .withoutEscapingSlashes])
    }
}

public enum MCPToolError: Error, CustomStringConvertible, Equatable {
    case unknownTool(String)
    case missing(String)
    case invalid(String)

    public var description: String {
        switch self {
        case let .unknownTool(name): "Unknown tool: \(name)"
        case let .missing(field): "Missing argument: \(field)"
        case let .invalid(detail): "Invalid argument: \(detail)"
        }
    }
}

/// MCP のツール定義と、引数からリクエストへの変換
public enum MCPTools {
    private static let time: [String: Any] = ["type": "string", "description": "\"HH:mm\" (today, local time) or ISO 8601"]

    private static func tool(_ command: ControlCommand, _ description: String,
                             properties: [String: Any] = [:], required: [String] = [],
                             destructive: Bool = false) -> [String: Any] {
        var schema: [String: Any] = ["type": "object", "properties": properties]
        if !required.isEmpty { schema["required"] = required }
        let annotations: [String: Any] = command.isReadOnly
            ? ["readOnlyHint": true]
            : ["readOnlyHint": false, "destructiveHint": destructive]
        return ["name": command.rawValue, "description": description, "inputSchema": schema, "annotations": annotations]
    }

    public static let definitions: [[String: Any]] = [
        tool(.getStatus, "Current phase (focus/break/meeting...), remaining time, today's count and goal, meetings, workday end and outlook."),
        tool(.getPlan, "Today's upcoming timeline: when each focus session, break and meeting happens until the goal or workday end."),
        tool(.startFocus, "Start a focus session now. Optionally name the task.",
             properties: ["task": ["type": "string", "description": "What you will work on (optional)"]]),
        tool(.pause, "Pause the running focus session or break."),
        tool(.resume, "Resume a paused timer."),
        tool(.abortFocus, "Stop the current focus session without counting it.", destructive: true),
        tool(.setTask, "Set or change the current task name. Empty string clears it.",
             properties: ["task": ["type": "string"]]),
        tool(.addMeeting, "Schedule a meeting for today. At its start time the timer pauses into meeting mode (even during a break), and resumes asking to start focus when it ends.",
             properties: ["start": time, "end": time, "title": ["type": "string"]], required: ["start", "end"]),
        tool(.removeMeeting, "Remove a scheduled meeting by id (see get_status).",
             properties: ["id": ["type": "string", "description": "Meeting id"]], required: ["id"]),
        tool(.clearMeetings, "Remove all of today's scheduled meetings.", destructive: true),
        tool(.startMeeting, "Enter meeting mode now (stops the timer). Optionally for a number of minutes.",
             properties: ["minutes": ["type": "integer", "minimum": ControlLimits.meetingMinutes.lowerBound,
                                      "maximum": ControlLimits.meetingMinutes.upperBound]]),
        tool(.endMeeting, "End meeting mode now."),
        tool(.setWorkdayEnd, "Set what time today's work ends. Sessions that would run past it are not started. Use clear to remove.",
             properties: ["time": time, "clear": ["type": "boolean"]]),
        tool(.setTodayTarget, "Set today's goal (number of sessions) for today only. Use clear to go back to the default.",
             properties: ["target": ["type": "integer", "minimum": ControlLimits.dailyTarget.lowerBound,
                                     "maximum": ControlLimits.dailyTarget.upperBound], "clear": ["type": "boolean"]]),
        tool(.endDay, "Finish for today (stops the timer)."),
        tool(.resetDay, "Reset today's count to 0 and start the day over.", destructive: true),
        tool(.getSettings, "Current settings (durations, long break interval, daily goal, auto start, sound, display, language)."),
        tool(.updateSettings, "Change settings. Only the given fields change. allowAISkipBreak can only be changed in the app.",
             properties: [
                "focusMinutes": ["type": "integer", "minimum": 1, "maximum": 180],
                "shortBreakMinutes": ["type": "integer", "minimum": 1, "maximum": 60],
                "longBreakMinutes": ["type": "integer", "minimum": 1, "maximum": 120],
                "longBreakInterval": ["type": "integer", "minimum": 1, "maximum": 12],
                "dailyTarget": ["type": "integer", "minimum": 1, "maximum": 30],
                "autoStartFocus": ["type": "boolean", "description": "Start the next session automatically after a break"],
                "soundEnabled": ["type": "boolean"],
                "showEndTime": ["type": "boolean"],
                "showSeconds": ["type": "boolean"],
                "language": ["type": "string", "enum": ["system", "ja", "en"]],
             ]),
        tool(.skipBreak, "End the current break early. Only works if the user allowed AI break skipping in the app settings."),
    ]

    public static func request(for name: String, arguments args: [String: Any], now: Date) throws -> ControlRequest {
        guard let command = ControlCommand(rawValue: name) else { throw MCPToolError.unknownTool(name) }
        var request = ControlRequest(command, client: "mcp")

        func date(_ key: String) throws -> Date? {
            guard let text = args[key] as? String else { return nil }
            guard let date = TimeInput.parse(text, now: now) else { throw MCPToolError.invalid("\(key)=\(text)") }
            return date
        }
        func int(_ key: String) -> Int? { (args[key] as? NSNumber)?.intValue }
        func bool(_ key: String) -> Bool? { (args[key] as? NSNumber)?.boolValue }

        switch command {
        case .startFocus, .setTask:
            request.task = args["task"] as? String
        case .addMeeting:
            guard let start = try date("start") else { throw MCPToolError.missing("start") }
            guard let end = try date("end") else { throw MCPToolError.missing("end") }
            request.start = start
            request.end = end
            request.title = args["title"] as? String
        case .removeMeeting:
            guard let text = args["id"] as? String else { throw MCPToolError.missing("id") }
            guard let id = UUID(uuidString: text) else { throw MCPToolError.invalid("id=\(text)") }
            request.id = id
        case .startMeeting:
            request.minutes = int("minutes")
        case .setWorkdayEnd:
            request.time = try date("time")
            request.clear = bool("clear")
            if request.time == nil, request.clear != true { throw MCPToolError.missing("time") }
        case .setTodayTarget:
            request.target = int("target")
            request.clear = bool("clear")
            if request.target == nil, request.clear != true { throw MCPToolError.missing("target") }
        case .updateSettings:
            var values = SettingsValues()
            values.focusMinutes = int("focusMinutes")
            values.shortBreakMinutes = int("shortBreakMinutes")
            values.longBreakMinutes = int("longBreakMinutes")
            values.longBreakInterval = int("longBreakInterval")
            values.dailyTarget = int("dailyTarget")
            values.autoStartFocus = bool("autoStartFocus")
            values.soundEnabled = bool("soundEnabled")
            values.showEndTime = bool("showEndTime")
            values.showSeconds = bool("showSeconds")
            values.language = args["language"] as? String
            values.allowAISkipBreak = bool("allowAISkipBreak")
            request.settings = values
        default:
            break
        }
        return request
    }
}
