// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Motion",
    platforms: [.iOS(.v16)],
    products: [.library(name: "Motion", targets: ["Motion"])],
    targets: [
        .target(name: "Motion"),
        .testTarget(
            name: "MotionTests",
            dependencies: ["Motion"],
            resources: [
                .copy("../../shared/arrival.motion.json"),
                .copy("../../shared/parity.motion.json"),
                .copy("../../shared/parity.expected.json"),
            ]
        ),
    ]
)
