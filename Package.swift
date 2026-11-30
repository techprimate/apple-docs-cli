// swift-tools-version: 6.3

import PackageDescription

var packageDependencies: [Package.Dependency] = [
    .package(url: "https://github.com/apple/swift-argument-parser.git", from: "1.8.2"),
    .package(url: "https://github.com/apple/swift-log.git", exact: "1.17.2"),
    .package(url: "https://github.com/scinfu/SwiftSoup.git", from: "2.14.5"),
]
var cliDependencies: [Target.Dependency] = [
    .product(name: "ArgumentParser", package: "swift-argument-parser"),
    .product(name: "Logging", package: "swift-log"),
    .product(name: "SwiftSoup", package: "SwiftSoup"),
]

#if os(macOS)
    packageDependencies += [
        .package(
            url: "https://github.com/getsentry/sentry-apple-swift-log.git",
            exact: "9.36.0",
            traits: ["SentryFromSource"]
        ),
        .package(
            url: "https://github.com/getsentry/sentry-cocoa.git",
            // Temporary until https://github.com/getsentry/sentry-cocoa/pull/9820 is released.
            branch: "fix/metrickit-sdk-gate",
            traits: ["NoUIFramework"]
        ),
    ]
    cliDependencies += [
        .product(name: "SentrySwiftLog", package: "sentry-apple-swift-log"),
        .product(name: "SentrySPM", package: "sentry-cocoa"),
    ]
#endif

let package = Package(
    name: "apple-docs-cli",
    platforms: [.macOS(.v13)],
    products: [
        .executable(name: "apple-docs", targets: ["CLI"])
    ],
    dependencies: packageDependencies,
    targets: [
        .executableTarget(
            name: "CLI",
            dependencies: cliDependencies
        ),
        .testTarget(name: "CLITests", dependencies: ["CLI"]),
        .testTarget(name: "CLIIntegrationTests"),
    ],
    swiftLanguageModes: [.v6]
)
