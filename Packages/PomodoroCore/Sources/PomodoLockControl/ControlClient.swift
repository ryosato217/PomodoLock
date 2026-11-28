import Foundation

/// アプリが待ち受けるソケットの場所。アプリごと（バンドル ID ごと）に分ける
public enum ControlPaths {
    public static let defaultBundleID = "com.ryosato.pomodolock"

    /// データの置き場所。本番は ~/Library/Application Support/PomodoLock、
    /// それ以外のバンドル ID（開発用ビルドなど）は別フォルダにして、本番のデータに触れないようにする
    public static func supportDirectory(bundleID: String) -> URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let name = bundleID == defaultBundleID ? "PomodoLock" : "PomodoLock-\(bundleID)"
        return base.appendingPathComponent(name, isDirectory: true)
    }

    public static func socketURL(bundleID: String) -> URL {
        supportDirectory(bundleID: bundleID).appendingPathComponent("control.sock")
    }
}

public enum ControlClientError: Error, Equatable, CustomStringConvertible {
    case appNotRunning
    case io(String)
    case badResponse

    public var description: String {
        switch self {
        case .appNotRunning: "PomodoLock が起動していません。アプリを起動してから、もう一度試してください。"
        case let .io(detail): "PomodoLock との通信に失敗しました（\(detail)）。"
        case .badResponse: "PomodoLock から不正な応答が返りました。"
        }
    }
}

/// アプリのソケットに 1 リクエストを送り、1 レスポンスを受け取る
public struct ControlClient: Sendable {
    public var socketURL: URL
    public var timeout: TimeInterval

    public init(socketURL: URL, timeout: TimeInterval = 5) {
        self.socketURL = socketURL
        self.timeout = timeout
    }

    public func send(_ request: ControlRequest) throws -> ControlResponse {
        let fd = socket(AF_UNIX, SOCK_STREAM, 0)
        guard fd >= 0 else { throw ControlClientError.io("socket") }
        defer { close(fd) }

        var tv = timeval(tv_sec: Int(timeout), tv_usec: 0)
        setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &tv, socklen_t(MemoryLayout<timeval>.size))
        setsockopt(fd, SOL_SOCKET, SO_SNDTIMEO, &tv, socklen_t(MemoryLayout<timeval>.size))

        var address = try UnixSocketAddress.make(path: socketURL.path)
        let connected = withUnsafePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                connect(fd, $0, socklen_t(MemoryLayout<sockaddr_un>.size))
            }
        }
        guard connected == 0 else {
            if errno == ENOENT || errno == ECONNREFUSED { throw ControlClientError.appNotRunning }
            throw ControlClientError.io(String(cString: strerror(errno)))
        }

        var payload = try ControlJSON.encoder.encode(request)
        payload.append(0x0A)
        try payload.withUnsafeBytes { buffer in
            var offset = 0
            while offset < buffer.count {
                let written = write(fd, buffer.baseAddress! + offset, buffer.count - offset)
                guard written > 0 else { throw ControlClientError.io("write") }
                offset += written
            }
        }

        var received = Data()
        var chunk = [UInt8](repeating: 0, count: 4096)
        while !received.contains(0x0A) {
            let count = read(fd, &chunk, chunk.count)
            if count <= 0 { break }
            received.append(contentsOf: chunk[0..<count])
        }
        guard let line = received.split(separator: 0x0A).first,
              let response = try? ControlJSON.decoder.decode(ControlResponse.self, from: Data(line)) else {
            throw ControlClientError.badResponse
        }
        return response
    }
}

public enum UnixSocketAddress {
    public static func make(path: String) throws -> sockaddr_un {
        var address = sockaddr_un()
        address.sun_family = sa_family_t(AF_UNIX)
        let bytes = Array(path.utf8)
        let capacity = MemoryLayout.size(ofValue: address.sun_path)
        guard bytes.count < capacity else { throw ControlClientError.io("ソケットのパスが長すぎます") }
        withUnsafeMutableBytes(of: &address.sun_path) { raw in
            raw.copyBytes(from: bytes)
            raw[bytes.count] = 0
        }
        return address
    }
}
