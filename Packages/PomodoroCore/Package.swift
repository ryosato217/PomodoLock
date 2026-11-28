// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "PomodoroCore",
    platforms: [.macOS(.v14), .iOS(.v17), .watchOS(.v10)],
    products: [
        .library(name: "PomodoroCore", targets: ["PomodoroCore"]),
        // アプリ外（CLI・MCP サーバー）からアプリを操作するための取り決めとクライアント
        .library(name: "PomodoLockControl", targets: ["PomodoLockControl"]),
    ],
    targets: [
        .target(name: "PomodoroCore"),
        .target(name: "PomodoLockControl"),
        .testTarget(name: "PomodoroCoreTests", dependencies: ["PomodoroCore"]),
        .testTarget(name: "PomodoLockControlTests", dependencies: ["PomodoLockControl"]),
    ]
)
