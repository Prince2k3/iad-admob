// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "iAdAdMob", platforms: [.iOS(.v18)],
    products: [
        .library(name: "AdMobAdapter", type: .static, targets: ["AdMobAdapter"]),
        .library(name: "AdMobConsent", type: .static, targets: ["AdMobConsent"])
    ],
    dependencies: [
        .package(name: "iAd", url: "https://github.com/Prince2k3/iad.git", revision: "8a2cf7ec6545b5bf62b39842c45218b7f67123c2"),
        .package(url: "https://github.com/googleads/swift-package-manager-google-mobile-ads.git", exact: "13.13.0"),
        .package(url: "https://github.com/googleads/swift-package-manager-google-user-messaging-platform.git", exact: "3.1.0")
    ],
    targets: [
        .target(name: "AdMobAdapter", dependencies: [
            .product(name: "AdCore", package: "iAd"),
            .product(name: "AdRuntime", package: "iAd"),
            .product(name: "GoogleMobileAds", package: "swift-package-manager-google-mobile-ads")
        ], linkerSettings: [.linkedFramework("GoogleMobileAds")]),
        .target(name: "AdMobConsent", dependencies: [
            .product(name: "AdCore", package: "iAd"),
            .product(name: "AdRuntime", package: "iAd"),
            .product(name: "GoogleUserMessagingPlatform", package: "swift-package-manager-google-user-messaging-platform")
        ]),
        .testTarget(name: "AdMobAdapterTests", dependencies: ["AdMobAdapter", .product(name: "AdTesting", package: "iAd")]),
        .testTarget(name: "AdMobConsentTests", dependencies: ["AdMobConsent", .product(name: "AdTesting", package: "iAd")])
    ], swiftLanguageModes: [.v6]
)
