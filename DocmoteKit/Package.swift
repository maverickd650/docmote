// swift-tools-version: 6.1
import PackageDescription

let package = Package(
    name: "DocmoteKit",
    platforms: [.iOS("27.0"), .macOS("27.0")],
    products: [
        .library(name: "DocmoteKit", targets: ["DocmoteKit"])
    ],
    targets: [
        .target(name: "DocmoteKit"),
        .testTarget(name: "DocmoteKitTests", dependencies: ["DocmoteKit"], resources: [.copy("Fixtures")]),
    ],
    swiftLanguageModes: [.v6]
)
