// swift-tools-version:5.10
import PackageDescription

// WexydCore ist bewusst abhängigkeitsfrei und nutzt ausschließlich Foundation
// (+ FoundationNetworking auf Linux). Es darf niemals AppKit, SwiftUI oder
// andere Apple-only-Frameworks importieren — das wird per Linux-CI erzwungen.
let package = Package(
    name: "WexydCore",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .library(name: "WexydCore", targets: ["WexydCore"])
    ],
    targets: [
        .target(name: "WexydCore"),
        .testTarget(name: "WexydCoreTests", dependencies: ["WexydCore"]),
    ]
)
