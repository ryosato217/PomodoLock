import Foundation

/// `pomodolock` コマンドの引数を解釈して、アプリへのリクエストにする
public enum PomodoLockCLI {
    public enum Parsed: Equatable {
        case request(ControlRequest, json: Bool)
        case mcp
        case help
    }

    public struct UsageError: Error, CustomStringConvertible, Equatable {
        public var description: String
    }

    public static let usage = """
    Usage: pomodolock <command> [options]

      status [--json]                     現在の状態 / current status
      plan [--json]                       今日の見通し / today's timeline
      start [TASK]                        作業を開始 / start a focus session
      pause | resume | abort              一時停止・再開・中止
      task [TASK]                         作業名を変更（空で消去）/ set task name
      meeting start [--minutes N]         今すぐ MTG / meeting mode now
      meeting end                         MTG を終了
      schedule add HH:mm-HH:mm [--title TEXT]   MTG の予定を追加
      schedule remove ID | clear | list   予定の削除・全削除・一覧
      day until HH:mm | until --clear     終業時刻 / workday end
      day target N | target --clear       今日だけの目標回数
      day end | reset                     今日はここまで・リセット
      settings [--json]                   設定を表示
      settings set KEY=VALUE ...          設定を変更（例: focusMinutes=50 autoStartFocus=true）
      skip-break                          休憩をスキップ（アプリで許可したときだけ）
      mcp                                 MCP サーバーとして起動（AI ツールから使う）

    Times: "HH:mm" (today) or ISO 8601.
    """

    public static func parse(_ arguments: [String], now: Date = Date()) throws -> Parsed {
        var args = arguments
        let json = args.contains("--json")
        args.removeAll { $0 == "--json" }
        guard let command = args.first else { return .help }
        let rest = Array(args.dropFirst())

        func request(_ command: ControlCommand) -> ControlRequest { ControlRequest(command, client: "cli") }
        func option(_ name: String) -> String? {
            guard let index = rest.firstIndex(of: name), index + 1 < rest.count else { return nil }
            return rest[index + 1]
        }
        func positional() -> [String] {
            var result: [String] = []
            var skip = false
            for arg in rest {
                if skip { skip = false; continue }
                if arg.hasPrefix("--") { skip = !["--clear"].contains(arg); continue }
                result.append(arg)
            }
            return result
        }
        func time(_ text: String) throws -> Date {
            guard let date = TimeInput.parse(text, now: now) else { throw UsageError(description: "時刻の形式が不正です: \(text)") }
            return date
        }

        switch command {
        case "help", "-h", "--help": return .help
        case "mcp": return .mcp
        case "status": return .request(request(.getStatus), json: json)
        case "plan": return .request(request(.getPlan), json: json)
        case "pause": return .request(request(.pause), json: json)
        case "resume": return .request(request(.resume), json: json)
        case "abort": return .request(request(.abortFocus), json: json)
        case "skip-break": return .request(request(.skipBreak), json: json)
        case "start", "task":
            var r = request(command == "start" ? .startFocus : .setTask)
            let words = positional()
            r.task = option("--task") ?? (words.isEmpty ? nil : words.joined(separator: " "))
            if command == "task", r.task == nil { r.task = "" }
            return .request(r, json: json)
        case "meeting":
            switch rest.first {
            case "start":
                var r = request(.startMeeting)
                if let text = option("--minutes") {
                    guard let minutes = Int(text), ControlLimits.meetingMinutes.contains(minutes) else {
                        throw UsageError(description: "--minutes には 1〜\(ControlLimits.meetingMinutes.upperBound) の数を指定してください")
                    }
                    r.minutes = minutes
                }
                return .request(r, json: json)
            case "end": return .request(request(.endMeeting), json: json)
            default: throw UsageError(description: "meeting start | meeting end")
            }
        case "schedule":
            let words = positional()
            switch words.first {
            case "add":
                guard words.count >= 2, let range = TimeInput.parseRange(words[1], now: now) else {
                    throw UsageError(description: "schedule add HH:mm-HH:mm [--title TEXT]")
                }
                var r = request(.addMeeting)
                r.start = range.0
                r.end = range.1
                r.title = option("--title") ?? (words.count > 2 ? words.dropFirst(2).joined(separator: " ") : nil)
                return .request(r, json: json)
            case "remove":
                guard words.count == 2, let id = UUID(uuidString: words[1]) else { throw UsageError(description: "schedule remove ID") }
                var r = request(.removeMeeting)
                r.id = id
                return .request(r, json: json)
            case "clear": return .request(request(.clearMeetings), json: json)
            case "list": return .request(request(.getStatus), json: json)
            default: throw UsageError(description: "schedule add | remove | clear | list")
            }
        case "day":
            let words = positional()
            switch words.first {
            case "until":
                var r = request(.setWorkdayEnd)
                if rest.contains("--clear") { r.clear = true }
                else if words.count == 2 { r.time = try time(words[1]) }
                else { throw UsageError(description: "day until HH:mm | day until --clear") }
                return .request(r, json: json)
            case "target":
                var r = request(.setTodayTarget)
                if rest.contains("--clear") { r.clear = true }
                else if words.count == 2, let n = Int(words[1]), ControlLimits.dailyTarget.contains(n) { r.target = n }
                else { throw UsageError(description: "day target N (1〜\(ControlLimits.dailyTarget.upperBound)) | day target --clear") }
                return .request(r, json: json)
            case "end": return .request(request(.endDay), json: json)
            case "reset": return .request(request(.resetDay), json: json)
            default: throw UsageError(description: "day until | target | end | reset")
            }
        case "settings":
            let words = positional()
            guard words.first == "set" else { return .request(request(.getSettings), json: json) }
            var values = SettingsValues()
            for pair in words.dropFirst() {
                let kv = pair.split(separator: "=", maxSplits: 1).map(String.init)
                guard kv.count == 2 else { throw UsageError(description: "KEY=VALUE の形で指定してください: \(pair)") }
                try apply(key: kv[0], value: kv[1], to: &values)
            }
            guard !values.isEmpty else { throw UsageError(description: "settings set KEY=VALUE ...") }
            var r = request(.updateSettings)
            r.settings = values
            return .request(r, json: json)
        default:
            throw UsageError(description: "不明なコマンドです: \(command)\n\n\(usage)")
        }
    }

    static func apply(key: String, value: String, to values: inout SettingsValues) throws {
        func int() throws -> Int {
            guard let n = Int(value) else { throw UsageError(description: "\(key) には数を指定してください") }
            return n
        }
        func bool() throws -> Bool {
            switch value.lowercased() {
            case "true", "on", "yes", "1": return true
            case "false", "off", "no", "0": return false
            default: throw UsageError(description: "\(key) には true / false を指定してください")
            }
        }
        switch key {
        case "focusMinutes": values.focusMinutes = try int()
        case "shortBreakMinutes": values.shortBreakMinutes = try int()
        case "longBreakMinutes": values.longBreakMinutes = try int()
        case "longBreakInterval": values.longBreakInterval = try int()
        case "dailyTarget": values.dailyTarget = try int()
        case "autoStartFocus": values.autoStartFocus = try bool()
        case "soundEnabled": values.soundEnabled = try bool()
        case "showEndTime": values.showEndTime = try bool()
        case "showSeconds": values.showSeconds = try bool()
        case "language": values.language = value
        case "allowAISkipBreak": values.allowAISkipBreak = try bool()
        default: throw UsageError(description: "不明な設定です: \(key)")
        }
    }

    /// 応答を表示用の文字列にする
    public static func render(_ response: ControlResponse, json: Bool) -> String {
        if json {
            let data = (try? ControlJSON.prettyEncoder.encode(response)) ?? Data()
            return String(data: data, encoding: .utf8) ?? ""
        }
        if let error = response.error { return error }
        var text = response.message ?? (response.ok ? "OK" : "Error")
        if let settings = response.settings { text += "\n" + settingsLines(settings) }
        return text
    }

    /// 設定値を `settings set` にそのまま渡せる KEY=VALUE の形で並べる
    static func settingsLines(_ v: SettingsValues) -> String {
        let pairs: [(String, String?)] = [
            ("focusMinutes", v.focusMinutes.map(String.init)),
            ("shortBreakMinutes", v.shortBreakMinutes.map(String.init)),
            ("longBreakMinutes", v.longBreakMinutes.map(String.init)),
            ("longBreakInterval", v.longBreakInterval.map(String.init)),
            ("dailyTarget", v.dailyTarget.map(String.init)),
            ("autoStartFocus", v.autoStartFocus.map(String.init)),
            ("soundEnabled", v.soundEnabled.map(String.init)),
            ("showEndTime", v.showEndTime.map(String.init)),
            ("showSeconds", v.showSeconds.map(String.init)),
            ("language", v.language),
            ("allowAISkipBreak", v.allowAISkipBreak.map(String.init)),
        ]
        return pairs.compactMap { key, value in value.map { "  \(key)=\($0)" } }.joined(separator: "\n")
    }
}
