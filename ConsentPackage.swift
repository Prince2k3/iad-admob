// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "AdMobConsent", platforms: [.iOS(.v18)],
    products: [.library(name: "AdMobConsent", type: .static, targets: ["AdMobConsent"])],
    dependencies: [
        .package(name: "iAd", path: "../.."),
        .package(url: "https://github.com/googleads/swift-package-manager-google-user-messaging-platform.git", exact: "3.1.0")
    ],
    targets: [
        .target(name: "AdMobConsent", dependencies: [
            .product(name: "AdCore", package: "iAd"),
            .product(name: "AdRuntime", package: "iAd"),
            .product(name: "GoogleUserMessagingPlatform", package: "swift-package-manager-google-user-messaging-platform")
        ]),
        .testTarget(name: "AdMobConsentTests", dependencies: ["AdMobConsent", .product(name: "AdTesting", package: "iAd")])
    ], swiftLanguageModes: [.v6]
)
