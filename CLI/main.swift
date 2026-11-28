import Foundation
import PomodoLockControl

// `pomodolock` コマンド。PomodoLock.app/Contents/Helpers に同梱され、
// アプリのソケットへリクエストを送る。`pomodolock mcp` で MCP サーバーとして動く

/// このコマンドが入っているアプリ（~/.local/bin のリンク経由でも実体をたどる）
let executable = URL(fileURLWithPath: Bundle.main.executablePath ?? CommandLine.arguments[0]).resolvingSymlinksInPath()
let appURL: URL? = {
    let candidate = executable.deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    return candidate.pathExtension == "app" ? candidate : nil
}()
let appBundle = appURL.flatMap(Bundle.init(url:))
let bundleID = appBundle?.bundleIdentifier ?? ControlPaths.defaultBundleID
let version = appBundle?.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
let socketURL = ProcessInfo.processInfo.environment["POMODOLOCK_SOCKET"].map(URL.init(fileURLWithPath:))
    ?? ControlPaths.socketURL(bundleID: bundleID)
let client = ControlClient(socketURL: socketURL)

/// アプリが起動していなければ、裏で起動してからもう一度送る
func send(_ request: ControlRequest) throws -> ControlResponse {
    do {
        return try client.send(request)
    } catch ControlClientError.appNotRunning {
        guard let appURL else { throw ControlClientError.appNotRunning }
        let open = Process()
        open.executableURL = URL(fileURLWithPath: "/usr/bin/open")
        open.arguments = ["-g", appURL.path]
        try? open.run()
        open.waitUntilExit()
        for _ in 0..<40 {
            Thread.sleep(forTimeInterval: 0.25)
            if let response = try? client.send(request) { return response }
        }
        throw ControlClientError.appNotRunning
    }
}

func printError(_ text: String) {
    FileHandle.standardError.write(Data((text + "\n").utf8))
}

do {
    switch try PomodoLockCLI.parse(Array(CommandLine.arguments.dropFirst())) {
    case .help:
        print(PomodoLockCLI.usage)
    case .mcp:
        MCPServer(version: version, send: send).run()
    case let .request(request, json):
        let response = try send(request)
        print(PomodoLockCLI.render(response, json: json))
        exit(response.ok ? 0 : 1)
    }
} catch let error as PomodoLockCLI.UsageError {
    printError(error.description)
    exit(2)
} catch {
    printError("\(error)")
    exit(1)
}
