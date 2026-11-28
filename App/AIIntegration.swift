import AppKit
import PomodoLockControl

/// AI ツール・ターミナルとつなぐための手続き（設定画面の「AI 連携」から呼ぶ）
enum AIIntegration {
    /// アプリに同梱した `pomodolock` コマンド
    static var helperURL: URL {
        Bundle.main.bundleURL.appendingPathComponent("Contents/Helpers/pomodolock")
    }

    static var cliLinkURL: URL {
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".local/bin/pomodolock")
    }

    static var isCLIInstalled: Bool {
        (try? FileManager.default.destinationOfSymbolicLink(atPath: cliLinkURL.path)) == helperURL.path
    }

    /// ~/.local/bin/pomodolock にリンクを張る
    static func installCLI() throws {
        let fm = FileManager.default
        try fm.createDirectory(at: cliLinkURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        if (try? fm.destinationOfSymbolicLink(atPath: cliLinkURL.path)) != nil {
            try fm.removeItem(at: cliLinkURL)
        }
        try fm.createSymbolicLink(at: cliLinkURL, withDestinationURL: helperURL)
    }

    static var claudeCodeCommand: String {
        "claude mcp add --scope user pomodolock -- \"\(helperURL.path)\" mcp"
    }

    /// Codex（CLI・アプリ・IDE 拡張で共通の ~/.codex/config.toml に入る）
    static var codexCommand: String {
        "codex mcp add pomodolock -- \"\(helperURL.path)\" mcp"
    }

    /// Cursor・VS Code などの MCP 設定（mcpServers 形式）
    static var genericConfig: String {
        """
        {
          "mcpServers": {
            "pomodolock": {
              "command": "\(helperURL.path)",
              "args": ["mcp"]
            }
          }
        }
        """
    }

    static func copy(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }

    /// Claude Desktop 用の MCP Bundle（.mcpb）を作ってダウンロードフォルダに置き、開く。
    /// 中身はアプリ同梱のコマンドを呼ぶだけの起動スクリプトなので、アプリを更新しても作り直す必要はない
    @discardableResult
    static func exportMCPB() throws -> URL {
        let fm = FileManager.default
        let work = fm.temporaryDirectory.appendingPathComponent("pomodolock-mcpb-\(UUID().uuidString)")
        let server = work.appendingPathComponent("server")
        try fm.createDirectory(at: server, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: work) }

        let launcher = server.appendingPathComponent("pomodolock-mcp")
        try "#!/bin/sh\nexec \"\(helperURL.path)\" mcp\n".write(to: launcher, atomically: true, encoding: .utf8)
        try fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: launcher.path)

        if let icon = NSWorkspace.shared.icon(forFile: Bundle.main.bundlePath).pngData(size: 256) {
            try icon.write(to: work.appendingPathComponent("icon.png"))
        }

        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.1.0"
        let manifest: [String: Any] = [
            "manifest_version": "0.3",
            "name": "pomodolock",
            "display_name": "PomodoLock",
            "version": version,
            "description": "Control the PomodoLock Pomodoro timer: status, start/pause, meetings, workday end, settings.",
            "author": ["name": "PomodoLock"],
            "icon": "icon.png",
            "server": [
                "type": "binary",
                "entry_point": "server/pomodolock-mcp",
                "mcp_config": ["command": "${__dirname}/server/pomodolock-mcp", "args": [String]()],
            ],
            "tools": MCPTools.definitions.map { ["name": $0["name"] ?? "", "description": $0["description"] ?? ""] },
            "compatibility": ["platforms": ["darwin"]],
            "license": "MIT",
        ]
        let data = try JSONSerialization.data(withJSONObject: manifest, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
        try data.write(to: work.appendingPathComponent("manifest.json"))

        let output = fm.urls(for: .downloadsDirectory, in: .userDomainMask)[0].appendingPathComponent("PomodoLock.mcpb")
        try? fm.removeItem(at: output)
        let zip = Process()
        zip.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
        // 拡張属性を入れない（入れると ._ ファイルが混ざる）
        zip.arguments = ["-c", "-k", "--norsrc", "--noextattr", "--noacl", work.path, output.path]
        try zip.run()
        zip.waitUntilExit()
        guard zip.terminationStatus == 0 else { throw CocoaError(.fileWriteUnknown) }
        NSWorkspace.shared.open(output)
        return output
    }
}

private extension NSImage {
    func pngData(size: CGFloat) -> Data? {
        let rect = NSRect(x: 0, y: 0, width: size, height: size)
        guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size), pixelsHigh: Int(size),
                                         bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                         colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else { return nil }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        draw(in: rect)
        NSGraphicsContext.restoreGraphicsState()
        return rep.representation(using: .png, properties: [:])
    }
}
