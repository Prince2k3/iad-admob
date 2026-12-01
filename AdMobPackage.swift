// swift-tools-version: 6.0
import PackageDescription
let package = Package(
    name: "AdMobAdapter", platforms: [.iOS(.v18)],
    products: [.library(name: "AdMobAdapter", type: .static, targets: ["AdMobAdapter"])],
    dependencies: [
        .package(name: "iAd", path: "../.."),
        .package(url: "https://github.com/googleads/swift-package-manager-google-mobile-ads.git", exact: "13.13.0")
    ],
    targets: [
        .target(name: "AdMobAdapter", dependencies: [
            .product(name: "AdCore", package: "iAd"),
            .product(name: "AdRuntime", package: "iAd"),
            .product(name: "GoogleMobileAds", package: "swift-package-manager-google-mobile-ads")
        ], linkerSettings: [.linkedFramework("GoogleMobileAds")]),
        .testTarget(name: "AdMobAdapterTests", dependencies: ["AdMobAdapter", .product(name: "AdTesting", package: "iAd")])
    ], swiftLanguageModes: [.v6]
)
