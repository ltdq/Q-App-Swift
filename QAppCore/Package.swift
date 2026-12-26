// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "QAppCore",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        .library(name: "QAppCore", targets: ["QAppCore"]),
    ],
    targets: [
        // Apple 平台直接 `import SQLite3`；其余平台通过这里的系统库模块链接系统 sqlite3。
        .systemLibrary(name: "CSQLite", path: "Sources/CSQLite"),
        .target(
            name: "QAppCore",
            dependencies: ["CSQLite"],
            path: "Sources/QAppCore"
        ),
        .testTarget(
            name: "QAppCoreTests",
            dependencies: ["QAppCore", "CSQLite"],
            path: "Tests/QAppCoreTests"
        ),
    ]
)
