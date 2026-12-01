# iAd AdMob

Independent AdMob integration for iAd, Swift 6 and iOS 18+.

Repository: `git@github.com:Prince2k3/iad-admob.git`.

Two separately selectable static products:

- `AdMobAdapter`: Google Mobile Ads 13.13.0, depending on iAd's core/runtime.
- `AdMobConsent`: UMP 3.1.0, depending on iAd's core/runtime, without a target dependency on AdMobAdapter or Google Mobile Ads.

SwiftPM resolves both vendor dependencies at package level. Select only the products needed by your app. Link each static product once; hosted tests import through the application graph instead of linking a second copy.

## Private development

This is an unpublished extraction candidate. Its pinned iAd revision must be published before remote-only consumers can resolve it. Until then add the local iAd checkout as an Xcode package override alongside this package; `Examples/project.yml` demonstrates the override. No production core path dependency is present in this manifest. The pin now refers to the reviewed, cleaned core history; publish that core commit before remote-only installation.

Generate examples with `xcodegen generate --spec Examples/project.yml`. Run `Scripts/test.sh SIMULATOR_UDID` and `Scripts/test-consent.sh SIMULATOR_UDID`.

Provider configuration and consent lifecycle documentation live with their respective source targets. The root iAd repository contains provider-neutral contracts and UI integrations.

## Installation and configuration

### AdMob adapter

Add `https://github.com/Prince2k3/iad-admob.git` in Xcode and select `AdMobAdapter`; select `AdMobConsent` from the same package when using the consent integration. During private evaluation use the local iAd override described above.

```sh
git clone git@github.com:Prince2k3/iad-admob.git
cd iad-admob
```

`AdMobAdapter` pins Google Mobile Ads 13.13.0. Configure the AdMob application ID and provider-required metadata in your app. The Google examples include official test IDs and a UMP privacy flow; consult [Google's setup guide](https://developers.google.com/admob/ios/quick-start) and [UMP guide](https://developers.google.com/admob/ios/privacy) for application configuration.

The adapter product is static. Link it once in your application; hosted tests should import it through the application's dependency graph instead of separately linking another copy.

### Optional AdMob consent

Select the `AdMobConsent` product from this package to use `AdMobConsentController`. This package depends on UMP 3.1.0 and the root runtime; it has no dependency on Google Mobile Ads or `AdMobAdapter`. The upstream iAd package keeps its six SDK-free products.

The consent product is static. In hosted app tests, link it to the application once and import its module in tests through the host's dependency graph. Avoid separately linking the static product into both the app and its test bundle. The repository's consent verification scheme uses a minimal host, so the verification bundle links the component itself.

Retain one consent controller with your application-owned client. Register each scene context, call `gather(from:)` with that scene's presenter, and show a Privacy Options action when `privacyOptionsRequired` is true. Call `unregisterScene(id:)` when that scene disconnects. The controller updates eligibility, invalidates stale inventory, and coordinates forms with registered scenes' active ads. Apps choose where the Privacy Options action appears and configure their AdMob privacy messages and application metadata.


## AdMob configuration and privacy

After adding the adapter package, replace the provider at the application composition boundary. Your SwiftUI and UIKit feature placement calls remain the same:

```swift
import AdCore
import AdRuntime
import AdMobAdapter
import AdMobConsent

@MainActor
func makeAdMobClient() throws -> (client: AdClient, provider: AdMobProvider, consent: AdMobConsentController) {
    // Google's dedicated test units; use your own units for production delivery.
    let configuration = try AdMobConfiguration(adUnitIDs: [
        Placements.footer: "ca-app-pub-3940256099942544/2435281174",
        Placements.sponsor: "ca-app-pub-3940256099942544/2934735716",
        Placements.completed: "ca-app-pub-3940256099942544/4411468910"
    ])
    let provider = AdMobProvider(configuration: configuration)
    let route = AdRoute(providerIDs: [provider.id])
    let client = try AdClient(placements: [
        AdPlacement(id: Placements.footer, format: .adaptiveBanner, route: route),
        AdPlacement(id: Placements.sponsor, format: .mediumRectangle, route: route),
        AdPlacement(id: Placements.completed, format: .interstitial, route: route)
    ], providers: [provider])
    // Eligibility intentionally remains unknown until the application completes its privacy flow.
    let consent = AdMobConsentController(client: client, providerID: provider.id)
    return (client, provider, consent)
}

```

Register scene contexts with the returned consent controller before allowing presentation. Call `consent.gather(from: presenter)` from an active presenter in that scene. The library performs the UMP flow, checks `canRequestAds`, and updates eligibility revisions. Show a Privacy Options action when `consent.privacyOptionsRequired` is true and call `consent.showPrivacyOptions(from: presenter)` when selected. Unregister the context on actual scene disconnection, rather than when a full-screen ad temporarily covers content. ATT authorization is separate from ad-request eligibility. Custom privacy integrations can still update `client.setEligibility` directly instead of using the optional component.

Default interstitial policy allows five presentations per application process session and a 120-second interval. Customize `AdPolicy` per placement as needed. Banners adapt to actual host geometry, and mounted creative refresh follows the provider SDK's declared ownership.

AdMob adaptive banners default to `.largeAnchoredAdaptive`. For compact layouts, pass `bannerSizing: .anchoredAdaptive` to `AdMobConfiguration`, then measure reserved space with `AdMobProvider.bannerSize(width:isLandscape:sizing:)` using the same sizing selection. Supply your content pane's available width and its actual window-scene orientation. Measurement makes no ad request; invalid widths return zero. Medium rectangles remain 300 × 250 points. The DocC provider guide includes a complete configuration and measurement example.

Use `ads.activity.canResumeActivity` to gate gameplay or media: it combines scene activation with outstanding interruption tokens. Use `client.setDisabled(true)` to remove banners and prevent new loads and presentations. Persist purchases in your app. An already-invoked SDK presentation retains its normal dismissal lifecycle even if the caller cancels or ads become disabled.
