import Foundation
import Observation
import AdCore
import AdRuntime
import AdMobAdapter
import AdMobConsent

@MainActor @Observable final class AdMobDemoConfiguration {
    static let shared = AdMobDemoConfiguration()
    static let providerID = ProviderID("admob")
    static let footer = PlacementID("home-footer")
    static let sponsor = PlacementID("article-sponsor")
    static let completed = PlacementID("level-completed")
    let client: AdClient
    let consent: AdMobConsentController
    private init() {
        do {
            let configuration = try AdMobConfiguration(adUnitIDs: [
                Self.footer: "ca-app-pub-3940256099942544/2435281174",
                Self.sponsor: "ca-app-pub-3940256099942544/2934735716",
                Self.completed: "ca-app-pub-3940256099942544/4411468910"
            ])
            let route = AdRoute(providerIDs: [Self.providerID])
            let provider = AdMobProvider(configuration: configuration, id: Self.providerID)
            client = try AdClient(placements: [
                AdPlacement(id: Self.footer, format: .adaptiveBanner, route: route),
                AdPlacement(id: Self.sponsor, format: .mediumRectangle, route: route),
                AdPlacement(id: Self.completed, format: .interstitial, route: route)
            ], providers: [provider])
            consent = AdMobConsentController(client: client, providerID: Self.providerID)
        } catch { fatalError("Invalid sample configuration: \(error)") }
    }
}
