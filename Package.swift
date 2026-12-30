// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "PreGrant",
    platforms: [.macOS(.v15)],
    products: [.executable(name: "PreGrant", targets: ["PreGrant"])],
    targets: [
        .target(name: "PreGrantCore"),
        .executableTarget(name: "PreGrant", dependencies: ["PreGrantCore"]),
        .testTarget(name: "PreGrantCoreTests", dependencies: ["PreGrantCore"])
    ],
    swiftLanguageModes: [.v5]
)
