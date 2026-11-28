import Foundation
import PomodoLockControl

/// CLI・MCP サーバーからのリクエストを Unix ドメインソケットで受ける。
/// 接続が来たときだけ動く（待ち受け中は CPU を使わない）。本人のプロセスからの接続だけを受け付ける
final class ControlServer: @unchecked Sendable {
    typealias Handler = @MainActor (ControlRequest) -> ControlResponse

    private let socketURL: URL
    private let handler: Handler
    private let queue = DispatchQueue(label: "PomodoLock.control")
    private var listenFD: Int32 = -1
    private var source: DispatchSourceRead?

    init(socketURL: URL, handler: @escaping Handler) {
        self.socketURL = socketURL
        self.handler = handler
    }

    func start() {
        let path = socketURL.path
        let directory = socketURL.deletingLastPathComponent().path
        try? FileManager.default.createDirectory(atPath: directory, withIntermediateDirectories: true,
                                                 attributes: [.posixPermissions: 0o700])
        unlink(path) // 前回の終了時に残ったソケット

        let fd = socket(AF_UNIX, SOCK_STREAM, 0)
        guard fd >= 0, var address = try? UnixSocketAddress.make(path: path) else { return }
        let bound = withUnsafePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                Darwin.bind(fd, $0, socklen_t(MemoryLayout<sockaddr_un>.size))
            }
        }
        guard bound == 0, chmod(path, 0o600) == 0, listen(fd, 8) == 0 else {
            close(fd)
            return
        }
        listenFD = fd

        let source = DispatchSource.makeReadSource(fileDescriptor: fd, queue: queue)
        source.setEventHandler { [weak self] in self?.acceptConnection() }
        source.setCancelHandler { close(fd) }
        source.resume()
        self.source = source
    }

    func stop() {
        source?.cancel()
        source = nil
        unlink(socketURL.path)
    }

    private func acceptConnection() {
        let client = accept(listenFD, nil, nil)
        guard client >= 0 else { return }

        // 同じユーザーのプロセス以外は断る
        var uid: uid_t = 0
        var gid: gid_t = 0
        guard getpeereid(client, &uid, &gid) == 0, uid == getuid() else {
            close(client)
            return
        }

        var tv = timeval(tv_sec: 2, tv_usec: 0)
        setsockopt(client, SOL_SOCKET, SO_RCVTIMEO, &tv, socklen_t(MemoryLayout<timeval>.size))
        var noSigPipe: Int32 = 1
        setsockopt(client, SOL_SOCKET, SO_NOSIGPIPE, &noSigPipe, socklen_t(MemoryLayout<Int32>.size))

        var received = Data()
        var chunk = [UInt8](repeating: 0, count: 4096)
        while !received.contains(0x0A), received.count < 65_536 {
            let count = read(client, &chunk, chunk.count)
            if count <= 0 { break }
            received.append(contentsOf: chunk[0..<count])
        }

        guard let line = received.split(separator: 0x0A).first,
              let request = try? ControlJSON.decoder.decode(ControlRequest.self, from: Data(line)) else {
            reply(.failure("リクエストを読めませんでした / Invalid request"), to: client)
            return
        }

        let handler = handler
        DispatchQueue.main.async { [weak self] in
            let response = MainActor.assumeIsolated { handler(request) }
            self?.queue.async { self?.reply(response, to: client) }
        }
    }

    private func reply(_ response: ControlResponse, to client: Int32) {
        if var data = try? ControlJSON.encoder.encode(response) {
            data.append(0x0A)
            data.withUnsafeBytes { buffer in
                var offset = 0
                while offset < buffer.count {
                    let written = write(client, buffer.baseAddress! + offset, buffer.count - offset)
                    if written <= 0 { break }
                    offset += written
                }
            }
        }
        close(client)
    }
}
