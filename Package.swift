// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "Inputscape", platforms: [.macOS(.v14)],
    targets: [
        .systemLibrary(name: "CSQLite", providers: [.apt(["libsqlite3-dev"])]),
        .target(name: "Pulse", dependencies: ["CSQLite"]),
        .executableTarget(name: "Inputscape", dependencies: ["Pulse"]),
        .testTarget(name: "PulseTests", dependencies: ["Pulse"])
    ]
)
