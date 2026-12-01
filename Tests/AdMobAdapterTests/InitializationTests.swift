import Testing
import AdCore
@testable import AdMobAdapter

@Suite @MainActor struct InitializationTests {
    @Test func compatibleProviderIDsShareOneSDKStartup() async throws {
        let coordinator = GoogleAdsInitializationCoordinator()
        let first = GoogleAdsSpy(), second = GoogleAdsSpy()
        let configuration = try AdMobConfiguration(adUnitIDs: [PlacementID("one"): "unit"])
        let a = AdMobProvider(configuration: configuration, id: ProviderID("a"), facade: first, initialization: coordinator)
        let b = AdMobProvider(configuration: configuration, id: ProviderID("b"), facade: second, initialization: coordinator)
        async let one: Void = a.initialize()
        async let two: Void = b.initialize()
        _ = try await (one, two)
        #expect((first.calls + second.calls).filter { $0 == "configure" }.count == 1)
        #expect((first.calls + second.calls).filter { $0 == "start" }.count == 1)
    }

    @Test func conflictingPrivacyConfigurationCannotReconfigureStartedSDK() async throws {
        let coordinator = GoogleAdsInitializationCoordinator()
        let first = GoogleAdsSpy(), second = GoogleAdsSpy()
        let configuration = try AdMobConfiguration(adUnitIDs: [PlacementID("one"): "unit"])
        let conflicting = try AdMobConfiguration(adUnitIDs: [PlacementID("two"): "unit"], requestSettings: .init(collectsCoarseLocation: true))
        let a = AdMobProvider(configuration: configuration, facade: first, initialization: coordinator)
        let b = AdMobProvider(configuration: conflicting, facade: second, initialization: coordinator)
        try await a.initialize()
        do {
            try await b.initialize()
            Issue.record("An incompatible global SDK configuration must fail")
        } catch let failure as AdFailure { #expect(failure.kind == .invalidConfiguration) }
        #expect(first.calls == ["configure", "start"])
        #expect(second.calls.isEmpty)
    }
}
