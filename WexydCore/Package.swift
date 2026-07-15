// swift-tools-version:5.10
import PackageDescription

// WexydCore nutzt ausschließlich Foundation (+ FoundationNetworking auf Linux)
// und SwiftSoup — beides plattformunabhängig. Es darf niemals AppKit, SwiftUI
// oder andere Apple-only-Frameworks importieren; das wird per Linux-CI erzwungen.
// SwiftSoup ist pures Swift und baut auch unter Linux, die Portierbarkeit des
// Cores bleibt also erhalten.
let package = Package(
    name: "WexydCore",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .library(name: "WexydCore", targets: ["WexydCore"])
    ],
    dependencies: [
        .package(url: "https://github.com/scinfu/SwiftSoup.git", from: "2.7.0")
    ],
    targets: [
        .target(
            name: "WexydCore",
            dependencies: ["SwiftSoup"]
        ),
        .testTarget(name: "WexydCoreTests", dependencies: ["WexydCore"]),
    ]
)
