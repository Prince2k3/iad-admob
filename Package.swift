// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "iAdAdMob", platforms: [.iOS(.v18)],
    products: [
        .library(name: "AdMobAdapter", type: .static, targets: ["AdMobAdapter"]),
        .library(name: "AdMobConsent", type: .static, targets: ["AdMobConsent"])
    ],
    dependencies: [
        .package(name: "iAd", url: "https://github.com/Prince2k3/iad.git", revision: "c139ec0d3f3402fe19b5280738a7269329e9e977"),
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
