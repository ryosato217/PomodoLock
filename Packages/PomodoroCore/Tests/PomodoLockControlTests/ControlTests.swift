import XCTest
@testable import PomodoLockControl

final class TimeInputTests: XCTestCase {
    var calendar: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Asia/Tokyo")!
        return c
    }
    // 2026-10-06 10:00 JST
    let now = Date(timeIntervalSince1970: 1_791_248_400)

    func testParsesClockTimeAsToday() {
        let date = TimeInput.parse("13:05", now: now, calendar: calendar)!
        XCTAssertEqual(calendar.dateComponents([.year, .month, .day, .hour, .minute], from: date),
                       DateComponents(year: 2026, month: 10, day: 6, hour: 13, minute: 5))
    }

    func testRejectsBadInput() {
        XCTAssertNil(TimeInput.parse("25:00", now: now, calendar: calendar))
        XCTAssertNil(TimeInput.parse("13:5", now: now, calendar: calendar))
        XCTAssertNil(TimeInput.parse("lunch", now: now, calendar: calendar))
    }

    func testParsesISO8601AndRange() {
        XCTAssertEqual(TimeInput.parse("2026-10-06T13:00:00+09:00", now: now),
                       Date(timeIntervalSince1970: 1_791_259_200))
        let range = TimeInput.parseRange("13:00-14:30", now: now, calendar: calendar)!
        XCTAssertEqual(range.1.timeIntervalSince(range.0), 90 * 60)
        XCTAssertNotNil(TimeInput.parseRange("13:00〜14:00", now: now, calendar: calendar))
    }
}

final class CLITests: XCTestCase {
    let now = Date(timeIntervalSince1970: 1_791_248_400)

    func request(_ args: [String]) throws -> ControlRequest {
        guard case let .request(request, _) = try PomodoLockCLI.parse(args, now: now) else {
            XCTFail("not a request"); return ControlRequest(.getStatus)
        }
        return request
    }

    func testBasicCommands() throws {
        XCTAssertEqual(try PomodoLockCLI.parse([]), .help)
        XCTAssertEqual(try PomodoLockCLI.parse(["mcp"]), .mcp)
        XCTAssertEqual(try request(["status"]).command, .getStatus)
        XCTAssertEqual(try request(["start", "見積書", "作成"]).task, "見積書 作成")
        XCTAssertEqual(try request(["task"]).task, "")
        XCTAssertEqual(try request(["meeting", "start", "--minutes", "30"]).minutes, 30)
        guard case .request(_, json: true) = try PomodoLockCLI.parse(["status", "--json"]) else { return XCTFail() }
    }

    func testScheduleAndDay() throws {
        let add = try request(["schedule", "add", "13:00-14:00", "--title", "定例"])
        XCTAssertEqual(add.command, .addMeeting)
        XCTAssertEqual(add.title, "定例")
        XCTAssertEqual(add.end!.timeIntervalSince(add.start!), 3600)
        XCTAssertEqual(try request(["day", "until", "--clear"]).clear, true)
        XCTAssertEqual(try request(["day", "target", "5"]).target, 5)
        XCTAssertThrowsError(try PomodoLockCLI.parse(["day", "target", "zero"]))
        XCTAssertThrowsError(try PomodoLockCLI.parse(["day", "target", "31"]))
        XCTAssertThrowsError(try PomodoLockCLI.parse(["meeting", "start", "--minutes", "1441"]))
    }

    func testSettings() throws {
        let r = try request(["settings", "set", "focusMinutes=50", "autoStartFocus=on"])
        XCTAssertEqual(r.settings?.focusMinutes, 50)
        XCTAssertEqual(r.settings?.autoStartFocus, true)
        XCTAssertThrowsError(try PomodoLockCLI.parse(["settings", "set", "unknown=1"]))
    }

    func testRenderSettingsAsText() {
        var response = ControlResponse(ok: true, message: "現在の設定です")
        var values = SettingsValues()
        values.focusMinutes = 25
        values.autoStartFocus = false
        values.language = "ja"
        response.settings = values
        XCTAssertEqual(PomodoLockCLI.render(response, json: false),
                       "現在の設定です\n  focusMinutes=25\n  autoStartFocus=false\n  language=ja")
    }
}

final class MCPServerTests: XCTestCase {
    func call(_ server: MCPServer, _ message: [String: Any]) throws -> [String: Any] {
        let data = try JSONSerialization.data(withJSONObject: message)
        let reply = try XCTUnwrap(server.handle(data))
        return try XCTUnwrap(JSONSerialization.jsonObject(with: reply) as? [String: Any])
    }

    func testInitializeAndList() throws {
        let server = MCPServer(version: "1.0") { _ in ControlResponse(ok: true) }
        let initialize = try call(server, ["jsonrpc": "2.0", "id": 1, "method": "initialize",
                                           "params": ["protocolVersion": "2025-06-18"]])
        let result = try XCTUnwrap(initialize["result"] as? [String: Any])
        XCTAssertEqual(result["protocolVersion"] as? String, "2025-06-18")
        XCTAssertNil(server.handle(Data(#"{"jsonrpc":"2.0","method":"notifications/initialized"}"#.utf8)))

        let list = try call(server, ["jsonrpc": "2.0", "id": 2, "method": "tools/list"])
        let tools = try XCTUnwrap((list["result"] as? [String: Any])?["tools"] as? [[String: Any]])
        XCTAssertEqual(Set(tools.compactMap { $0["name"] as? String }), Set(ControlCommand.allCases.map(\.rawValue)))
    }

    func testToolCallBuildsRequest() throws {
        var received: ControlRequest?
        let server = MCPServer(version: "1.0") { request in
            received = request
            var response = ControlResponse(ok: true, message: "追加しました")
            response.status = nil
            return response
        }
        let reply = try call(server, ["jsonrpc": "2.0", "id": 3, "method": "tools/call",
                                      "params": ["name": "add_meeting", "arguments": ["start": "13:00", "end": "14:00", "title": "定例"]]])
        let result = try XCTUnwrap(reply["result"] as? [String: Any])
        XCTAssertEqual(result["isError"] as? Bool, false)
        XCTAssertEqual(received?.command, .addMeeting)
        XCTAssertEqual(received?.client, "mcp")
        XCTAssertEqual(received?.title, "定例")
    }

    func testToolErrors() throws {
        let server = MCPServer(version: "1.0") { _ in .failure("休憩のスキップは許可されていません") }
        let missing = try call(server, ["jsonrpc": "2.0", "id": 4, "method": "tools/call",
                                        "params": ["name": "add_meeting", "arguments": ["start": "13:00"]]])
        XCTAssertEqual((missing["result"] as? [String: Any])?["isError"] as? Bool, true)
        let refused = try call(server, ["jsonrpc": "2.0", "id": 5, "method": "tools/call",
                                        "params": ["name": "skip_break", "arguments": [:]]])
        XCTAssertEqual((refused["result"] as? [String: Any])?["isError"] as? Bool, true)
        let unknown = try call(server, ["jsonrpc": "2.0", "id": 6, "method": "nope"])
        XCTAssertNotNil(unknown["error"])
    }
}

final class ControlClientTests: XCTestCase {
    /// テスト用に、受けたリクエストのコマンド名をそのまま message に入れて返すサーバーを立てる
    func testRoundTripOverUnixSocket() throws {
        let path = NSTemporaryDirectory() + "pl-\(UUID().uuidString.prefix(8)).sock"
        let server = socket(AF_UNIX, SOCK_STREAM, 0)
        var address = try UnixSocketAddress.make(path: path)
        let bound = withUnsafePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { Darwin.bind(server, $0, socklen_t(MemoryLayout<sockaddr_un>.size)) }
        }
        XCTAssertEqual(bound, 0)
        listen(server, 1)
        defer { close(server); unlink(path) }

        let done = expectation(description: "served")
        DispatchQueue.global().async {
            let client = accept(server, nil, nil)
            var buffer = [UInt8](repeating: 0, count: 4096)
            let count = read(client, &buffer, buffer.count)
            let line = Data(buffer[0..<max(0, count)]).split(separator: 0x0A).first ?? Data()
            let request = try! ControlJSON.decoder.decode(ControlRequest.self, from: Data(line))
            var reply = try! ControlJSON.encoder.encode(ControlResponse(ok: true, message: request.command.rawValue))
            reply.append(0x0A)
            _ = reply.withUnsafeBytes { write(client, $0.baseAddress, $0.count) }
            close(client)
            done.fulfill()
        }

        let response = try ControlClient(socketURL: URL(fileURLWithPath: path)).send(ControlRequest(.getPlan))
        XCTAssertEqual(response.message, "get_plan")
        wait(for: [done], timeout: 5)
    }

    func testAppNotRunning() {
        let client = ControlClient(socketURL: URL(fileURLWithPath: NSTemporaryDirectory() + "missing.sock"))
        XCTAssertThrowsError(try client.send(ControlRequest(.getStatus))) {
            XCTAssertEqual($0 as? ControlClientError, .appNotRunning)
        }
    }
}
