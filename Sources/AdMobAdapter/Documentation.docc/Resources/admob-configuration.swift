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
