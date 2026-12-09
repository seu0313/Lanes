// swift-tools-version: 6.0
import PackageDescription

// The Swift sources live in ios/ beside android/ and react/. The manifest stays at the
// repository root so Swift Package Manager can resolve the package from its URL.
let package = Package(
    name: "Lanes",
    platforms: [.iOS(.v16)],
    products: [.library(name: "Lanes", targets: ["Lanes"])],
    targets: [
        .target(name: "Lanes", path: "ios/Sources/Lanes"),
        .testTarget(
            name: "LanesTests",
            dependencies: ["Lanes"],
            path: "ios/Tests/LanesTests",
            resources: [
                .copy("../../../shared/arrival.lanes.json"),
                .copy("../../../shared/parity.lanes.json"),
                .copy("../../../shared/parity.expected.json"),
            ]
        ),
    ]
)
