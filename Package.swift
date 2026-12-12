// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "Inputscape", platforms: [.macOS(.v14)],
    targets: [
        .target(name: "Pulse"),
        .executableTarget(name: "Inputscape", dependencies: ["Pulse"],
                          resources: [.copy("dashboard.html")]),
        .testTarget(name: "PulseTests", dependencies: ["Pulse"])
    ]
)
