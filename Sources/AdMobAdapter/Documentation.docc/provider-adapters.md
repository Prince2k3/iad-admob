# Working with providers

Use the fake provider for development and configure real SDKs at the application boundary.

## Exercise predictable states

`FakeAdProvider` makes no network requests. Set its FIFO `bannerResults` and `interstitialResults` to `.ready()`, `.noFill()`, `.failure(...)`, or `.hang` to exercise loading paths. Loaded fake sessions expose explicit event controls, and disposal removes them from the provider's active registry.

Inject `ManualAdClock` into both the provider and client to drive delays, expiry, retry, and timeout tests without real sleeps. `AdEventRecorder` can subscribe independently to normalized events. The repository test suites provide working examples.

## Configure AdMob

The separate `AdMobAdapter` package supplies `AdMobProvider` and a typed `AdMobConfiguration`. Map every routed placement to its own ad-unit ID. The runtime performs inert `PlacementValidating` checks during client creation, before SDK startup.

The tracked Google examples own their UMP integration, request eligibility updates, and privacy-options entry point. Your application can supply a different provider-specific privacy flow. Application metadata, account settings, and production ad-unit IDs remain application responsibilities.

## Implement another adapter

Conform to `AdProvider` and `BannerProviding`, `InterstitialProviding`, or both. These interfaces live in `AdRuntime`; the runtime does not import concrete adapter packages.

- Keep SDK objects and callbacks on the main actor.
- Declare supported formats, banner refresh ownership, and full-screen concurrency scope.
- Return a retained banner session with its controller before loading, so the host can mount it.
- Report actual creative size, creative-cycle identity, and SDK-owned impression/click events.
- Return an expiring, single-use interstitial handle and validate the supplied scene-local presenter.
- Dispose idempotently and reject obsolete or duplicate callbacks.
- Keep full-screen handles alive until authoritative failure or dismissal, even when the caller cancels.

Prefer a facade around the provider SDK so deterministic tests can script delegate events. The AdMob adapter demonstrates this boundary; only its live facade imports Google Mobile Ads.

## See Also

- <doc:installation>
- <doc:lifecycle-and-privacy>
