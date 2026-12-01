// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "iAdAdMob", platforms: [.iOS(.v18)],
    products: [
        .library(name: "AdMobAdapter", type: .static, targets: ["AdMobAdapter"]),
        .library(name: "AdMobConsent", type: .static, targets: ["AdMobConsent"])
    ],
    dependencies: [
        .package(url: "https://github.com/Prince2k3/iad.git", exact: "0.5.0"),
        .package(url: "https://github.com/googleads/swift-package-manager-google-mobile-ads.git", exact: "13.13.0"),
        .package(url: "https://github.com/googleads/swift-package-manager-google-user-messaging-platform.git", exact: "3.1.0")
    ],
    targets: [
        .target(name: "AdMobAdapter", dependencies: [
            .product(name: "AdCore", package: "iad"),
            .product(name: "AdRuntime", package: "iad"),
            .product(name: "GoogleMobileAds", package: "swift-package-manager-google-mobile-ads")
        ], linkerSettings: [.linkedFramework("GoogleMobileAds")]),
        .target(name: "AdMobConsent", dependencies: [
            .product(name: "AdCore", package: "iad"),
            .product(name: "AdRuntime", package: "iad"),
            .product(name: "GoogleUserMessagingPlatform", package: "swift-package-manager-google-user-messaging-platform")
        ]),
        .testTarget(name: "AdMobAdapterTests", dependencies: ["AdMobAdapter", .product(name: "AdTesting", package: "iad")]),
        .testTarget(name: "AdMobConsentTests", dependencies: ["AdMobConsent", .product(name: "AdTesting", package: "iad")])
    ], swiftLanguageModes: [.v6]
)
