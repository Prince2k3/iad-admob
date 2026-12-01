# Working with providers

Use the fake provider for development and configure real SDKs at the application boundary.

## Exercise predictable states

`FakeAdProvider` makes no network requests. Set its FIFO `bannerResults`, `interstitialResults`, and `rewardedResults` to `.ready()`, `.noFill()`, `.failure(...)`, or `.hang` to exercise loading paths. Loaded fake sessions expose explicit event controls, and disposal removes them from the provider's active registry. Rewarded handles can earn a reward or dismiss without earning one, so tests can distinguish fulfillment from presentation completion.

Inject `ManualAdClock` into both the provider and client to drive delays, expiry, retry, and timeout tests without real sleeps. `AdEventRecorder` can subscribe independently to normalized events. The repository test suites provide working examples.

## Configure AdMob

The separate `AdMobAdapter` package supplies `AdMobProvider` and a typed `AdMobConfiguration`. Map every routed placement to its own ad-unit ID. The runtime performs inert `PlacementValidating` checks during client creation, before SDK startup.

The tracked Google examples use the optional `AdMobConsent` package for UMP orchestration and eligibility revisions. Apps own the presenter, scene lifecycle, and privacy-options entry point. Your application can supply a different provider-specific privacy flow. Application metadata, account settings, and production ad-unit IDs remain application responsibilities. See <doc:admob-consent> for the reusable controller.

## Measure compact AdMob banners

`AdMobConfiguration` defaults to `.largeAnchoredAdaptive`. Choose `.anchoredAdaptive` explicitly when the application needs Google's standard, more compact anchored banner sizing. This setting affects adaptive banners; medium rectangles remain 300 × 250 points.

Use the same sizing selection, available content width, and window-scene orientation for preflight measurement and display:

```swift
import UIKit
import AdCore
import AdMobAdapter

@MainActor
func compactFooter(
    adUnitID: String,
    availableWidth: CGFloat,
    scene: UIWindowScene
) throws -> (configuration: AdMobConfiguration, size: CGSize) {
    let configuration = try AdMobConfiguration(
        adUnitIDs: [PlacementID("footer"): adUnitID],
        bannerSizing: .anchoredAdaptive
    )
    let orientation = scene.effectiveGeometry.interfaceOrientation
    guard orientation.isPortrait || orientation.isLandscape else {
        return (configuration, .zero)
    }
    let size = AdMobProvider.bannerSize(
        width: availableWidth,
        isLandscape: orientation.isLandscape,
        sizing: configuration.bannerSizing
    )
    return (configuration, size)
}
```

Measurement does not initialize the ad SDK or request inventory. Widths are floored to whole points to match runtime layout; invalid or nonpositive widths return zero. Use the content pane's available width after safe-area and hinge exclusions, rather than the physical screen width. Read orientation from that pane's actual window scene, since pane aspect ratio does not necessarily match interface orientation.

Reserve the measured height through `.reserve(height:)` when stable space before loading is needed. The loaded creative's reported size remains authoritative; UIKit hosts expose `onHeightChange` for reconciliation. Adaptive requests wait until the provider controller is attached to a window scene with a known orientation. Repeated layout and visibility updates do not request a fresh ad; width or portrait/landscape changes can invalidate the loaded layout even when the host width stays constant.

Google SDK 13 deprecates the standard compact size helpers in favor of large adaptive sizing. The compact option intentionally uses those available helpers for applications preserving an existing compact layout; it does not change the adapter default.

## Implement another adapter

Conform to `AdProvider` and the format-specific `BannerProviding`, `InterstitialProviding`, or `RewardedProviding` protocols. These interfaces live in `AdRuntime`; the runtime does not import concrete adapter packages.

- Keep SDK objects and callbacks on the main actor.
- Declare supported formats, banner refresh ownership, and full-screen concurrency scope.
- Return a retained banner session with its controller before loading, so the host can mount it.
- Report actual creative size, creative-cycle identity, and SDK-owned impression/click events.
- Return expiring, single-use full-screen handles and validate the supplied scene-local presenter.
- Report `.rewardEarned` only when the provider confirms a reward. Dismissal alone does not earn one. Deliver the earned event before the terminal dismissal event; callbacks after termination are ignored.
- Dispose idempotently and reject obsolete or duplicate callbacks.
- Keep full-screen handles alive until authoritative failure or dismissal, even when the caller cancels.

Prefer a facade around the provider SDK so deterministic tests can script delegate events. The AdMob adapter demonstrates this boundary; only its live facade imports Google Mobile Ads.

## See Also

- <doc:installation>
- <doc:lifecycle-and-privacy>
