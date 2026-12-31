// swift-tools-version: 6.2
import PackageDescription

let settings: [SwiftSetting] = [.enableUpcomingFeature("BareSlashRegexLiterals")]

let package = Package(
    name: "Burrow",
    platforms: [.macOS("26.0")],
    dependencies: [.package(url: "https://github.com/migueldeicaza/SwiftTerm.git", exact: "1.99.6")],
    targets: [
        .target(name: "BurrowKit", swiftSettings: settings),
        .executableTarget(name: "Burrow", dependencies: ["BurrowKit", .product(name: "SwiftTerm", package: "SwiftTerm")], swiftSettings: settings),
        .testTarget(name: "BurrowKitTests", dependencies: ["BurrowKit"], swiftSettings: settings),
    ],
    swiftLanguageModes: [.v5]
)
