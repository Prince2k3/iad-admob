# iAd AdMob

AdMob integration for [iAd](https://github.com/Prince2k3/iad), with SwiftUI and UIKit support. Supports adaptive banners, 320 × 50 banners, 300 × 250 rectangles, interstitials, and rewarded ads.

## Requirements

- iOS / iPadOS 18 or later.
- Swift 6.
- Swift Package Manager.

## Installation

In Xcode, choose **File → Add Package Dependencies** and enter:

```text
https://github.com/Prince2k3/iad-admob.git
```

Select version **0.6.0** and add the products you need:

| Product | Purpose |
| --- | --- |
| `AdMobAdapter` | Google Mobile Ads integration |
| `AdMobConsent` | Optional UMP consent and Privacy Options integration |

For a Swift package:

```swift
.package(url: "https://github.com/Prince2k3/iad-admob.git", exact: "0.6.0")
```

Reference products with `.product(name: "AdMobAdapter", package: "iad-admob")` or `.product(name: "AdMobConsent", package: "iad-admob")`. Add [iAd](https://github.com/Prince2k3/iad#installation) and select its `iAd` product for SwiftUI and UIKit APIs.

The package uses Google Mobile Ads 13.13.0 and UMP 3.1.0. `AdMobConsent` can be used independently of `AdMobAdapter`.

## Configuration

Add your AdMob application ID to `Info.plist` as `GADApplicationIdentifier` and configure your app using [Google's setup guide](https://developers.google.com/admob/ios/quick-start).

Create a provider, map your placement IDs to AdMob ad units, and register it with your client:

```swift
import iAd
import AdMobAdapter
import AdMobConsent

enum Placements {
    static let footer = PlacementID("home-footer")
    static let completed = PlacementID("item-completed")
}

@MainActor
func makeAdMobClient() throws -> (client: AdClient, consent: AdMobConsentController) {
    // Google's test ad units. Replace these with your own units for production.
    let configuration = try AdMobConfiguration(adUnitIDs: [
        Placements.footer: "ca-app-pub-3940256099942544/2435281174",
        Placements.completed: "ca-app-pub-3940256099942544/4411468910"
    ])
    let provider = AdMobProvider(configuration: configuration)
    let route = AdRoute(providerIDs: [provider.id])
    let client = try AdClient(placements: [
        AdPlacement(id: Placements.footer, format: .adaptiveBanner, route: route),
        AdPlacement(id: Placements.completed, format: .interstitial, route: route)
    ], providers: [provider])
    let consent = AdMobConsentController(client: client, providerID: provider.id)
    return (client, consent)
}
```

Retain the client and consent controller at application scope. Use iAd's `.adHost(client:)` and `AdBanner` in SwiftUI, or `AdContainerViewController` in UIKit. See the [iAd usage examples](https://github.com/Prince2k3/iad#swiftui) for scene setup and presentation.

### Consent

Configure your privacy messages in AdMob using [Google's UMP guide](https://developers.google.com/admob/ios/privacy).

- Register each scene context with `consent.registerScene(_:)`.
- Call `await consent.gather(from: presenter)` from an active presenter.
- When `privacyOptionsRequired` is true, provide an action that calls `await consent.showPrivacyOptions(from: presenter)`.
- Call `consent.unregisterScene(id:)` when the scene disconnects.

The controller updates provider eligibility and coordinates consent forms with ad presentations across scenes. ATT authorization is separate. If you use your own privacy flow, update `client.setEligibility(_:for:)` when your application permits ad requests.

### Banner sizing

Adaptive banners default to `.largeAnchoredAdaptive`. For compact layouts, pass `bannerSizing: .anchoredAdaptive` to `AdMobConfiguration`. Measure reserved space with `AdMobProvider.bannerSize(width:isLandscape:sizing:)`, using the same sizing mode and your content pane's width and orientation. Measurement does not request an ad.

## Documentation and examples

Build documentation in Xcode for `AdMobAdapter` or `AdMobConsent` to browse API guides and tutorials.

To run the SwiftUI and UIKit examples, install XcodeGen and check out iAd beside this repository:

```sh
xcodegen generate --spec Examples/project.yml
open Examples/AdMobExamples.xcodeproj
```

The examples use Google's test ad units. Run the verification suites with a simulator UDID:

```sh
Scripts/test.sh "$SIMULATOR_UDID"
Scripts/test-consent.sh "$SIMULATOR_UDID"
```
