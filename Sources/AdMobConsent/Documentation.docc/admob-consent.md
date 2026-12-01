# Coordinate AdMob consent

Use the optional `AdMobConsent` product to coordinate Google UMP forms and iAd eligibility in SwiftUI and UIKit apps.

## Keep one application-owned controller

Install `Adapters/AdMobConsent` alongside the SDK-free root package. This component depends on UMP and the runtime, without depending on Google Mobile Ads or `AdMobAdapter`. Keep one `AdMobConsentController` with the application's shared `AdClient`, using the same provider ID as its AdMob provider.

```swift
import UIKit
import AdCore
import AdRuntime
import AdMobConsent

@MainActor
func makeConsent(
    client: AdClient,
    providerID: ProviderID,
    isTaggedForUnderAgeOfConsent: Bool
) -> AdMobConsentController {
    let configuration = AdMobConsentConfiguration(
        isTaggedForUnderAgeOfConsent: isTaggedForUnderAgeOfConsent
    )
    return AdMobConsentController(
        client: client, providerID: providerID, configuration: configuration
    )
}

@MainActor
func preparePrivacy(
    consent: AdMobConsentController,
    scene: SceneAds,
    presenter: UIViewController
) async {
    consent.registerScene(scene)
    await consent.gather(from: presenter)
}
```

The example expects the caller to supply its age-treatment decision, retain the controller, and obtain the presenter from that scene's own window. `AdMobConsentConfiguration` forwards `isTaggedForUnderAgeOfConsent` to UMP; its default is false and does not determine the user's age. The app chooses when its UI is ready for consent gathering. Invalid or obstructed presenters leave the operation available for a later retry. UIKit scene delegates can register on connection and unregister on disconnection. SwiftUI owners should pair registration with the actual scene context lifetime, not a content view's temporary disappearance during an ad.

## Let the controller own eligibility

The controller updates consent information, loads and presents any required form, then uses UMP's `canRequestAds` decision to update iAd eligibility. A failed update can still use a valid UMP decision; the app should not substitute its own cached consent string. Relevant preference refreshes increment `revision`, invalidating stale pending requests and unpresented inventory.

Register every scene that shares the client before presenting ads. Consent operations block new requests and wait for registered scenes' existing interruptions to end. An in-flight SDK ad remains tracked even after its screen or scene coordinator is disposed. Concurrent consent callers share the active operation; cancelling a caller does not release an on-screen form's gate early.

## Provide the Privacy Options entry point

Read the observable `privacyOptionsRequired` property to decide whether to show the action. When selected, call `showPrivacyOptions(from:)` with an active presenter from that window. SwiftUI can read the controller's observable properties directly; UIKit can observe them or use `eligibilityDidChange` to refresh application readiness.

Call `unregisterScene(id:)` when a scene disconnects. Its active SDK interruption remains registered until the terminal event, so a retiring scene cannot accidentally allow a privacy form over an existing ad.

Application metadata, privacy-message configuration, age-related application decisions, ATT authorization, and microphone permission remain application responsibilities. Google's [UMP integration guide](https://developers.google.com/admob/ios/privacy) describes provider setup. `status` supplies diagnostic text; apps can provide their own localized UI labels.

## See Also

- <doc:installation>
- <doc:lifecycle-and-privacy>
- <doc:provider-adapters>
