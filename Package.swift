// swift-tools-version: 6.2
import PackageDescription

let settings: [SwiftSetting] = [.enableUpcomingFeature("BareSlashRegexLiterals")]

let package = Package(
    name: "Topsoil",
    platforms: [.macOS("26.0")],
    dependencies: [.package(url: "https://github.com/migueldeicaza/SwiftTerm.git", exact: "1.99.6")],
    targets: [
        .target(name: "TopsoilKit", swiftSettings: settings),
        .executableTarget(name: "Topsoil", dependencies: ["TopsoilKit", .product(name: "SwiftTerm", package: "SwiftTerm")], swiftSettings: settings),
        .testTarget(name: "TopsoilKitTests", dependencies: ["TopsoilKit"], swiftSettings: settings),
    ],
    swiftLanguageModes: [.v5]
)
