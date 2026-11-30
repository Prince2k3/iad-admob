import Foundation
import UIKit
import Testing
import AdCore
import AdRuntime
import AdTesting
@testable import AdMobAdapter

@Suite @MainActor struct AdapterTests {
    let id = PlacementID("test")
    func configuration() throws -> AdMobConfiguration { try AdMobConfiguration(adUnitIDs: [id: "test-unit"]) }
    func placement(_ format: AdFormat) -> AdPlacement { AdPlacement(id: id, format: format, route: AdRoute(providerIDs: [ProviderID("admob")])) }

    @Test func rejectsEmptyConfiguration() {
        #expect(throws: AdFailure.self) { try AdMobConfiguration(adUnitIDs: [:]) }
        #expect(throws: AdFailure.self) { try AdMobConfiguration(adUnitIDs: [id: "  "]) }
    }
    @Test func unmappedPlacementIsRejectedBeforeStartup() throws {
        let spy = GoogleAdsSpy()
        let provider = AdMobProvider(configuration: try configuration(), facade: spy)
        let missing = AdPlacement(id: PlacementID("unmapped"), format: .interstitial, route: AdRoute(providerIDs: [provider.id]))
        #expect(throws: AdFailure.self) { try AdClient(placements: [missing], providers: [provider]) }
        #expect(spy.calls.isEmpty)
    }
    @Test func requestSettingsPrecedeIdempotentStartup() async throws {
        let spy = GoogleAdsSpy()
        let provider = AdMobProvider(configuration: try configuration(), facade: spy)
        async let first: Void = provider.initialize()
        async let second: Void = provider.initialize()
        _ = try await (first, second)
        #expect(spy.calls == ["configure", "start"])
    }
    @Test func eligibilityBlocksStartup() async throws {
        let spy = GoogleAdsSpy()
        let provider = AdMobProvider(configuration: try configuration(), facade: spy)
        let client = try AdClient(placements: [placement(.interstitial)], providers: [provider])
        let scene = client.makeScene(); scene.setActive(true)
        client.setEligibility(.blocked("privacy"), for: provider.id)
        #expect(await scene.prepare(id) == false)
        #expect(spy.calls.isEmpty)
        scene.dispose()
    }
    @Test func bannerCyclesStaleCallbacksAndDisposal() throws {
        let spy = GoogleAdsSpy()
        let provider = AdMobProvider(configuration: try configuration(), facade: spy)
        let session = try provider.makeBanner(placement: placement(.adaptiveBanner))
        let windowScene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: windowScene)
        window.rootViewController = session.viewController; window.makeKeyAndVisible(); window.layoutIfNeeded()
        defer { window.isHidden = true; window.rootViewController = nil }
        var events: [ProviderBannerEvent] = []
        let token = session.observe { events.append($0) }
        session.load(width: 320, requestID: RequestID())
        let first = try #require(spy.banners.first)
        let oldCallback = first.event
        first.event?(.received(size: CGSize(width: 320, height: 50), creativeID: "one"))
        first.event?(.received(size: CGSize(width: 320, height: 50), creativeID: "one"))
        first.event?(.impression)
        first.event?(.received(size: CGSize(width: 320, height: 50), creativeID: "two"))
        #expect(events.count == 4)
        #expect(events[2] == .contentInvalidated)
        if case let .ready(_, cycle1) = events[0], case let .ready(_, cycle2) = events[3] { #expect(cycle1 != cycle2) }
        else { Issue.record("Expected distinct creative cycles") }
        session.load(width: 400, requestID: RequestID())
        #expect(first.disposalCount == 1)
        oldCallback?(.clicked)
        #expect(events.count == 4)
        session.dispose(); session.dispose()
        #expect(spy.banners.last?.disposalCount == 1)
        token.cancel()
    }
    @Test func normalizationUsesSanitizedCodes() async throws {
        let spy = GoogleAdsSpy(); spy.loadFailure = GoogleAdsError(kind: .noFill, code: 1)
        let provider = AdMobProvider(configuration: try configuration(), facade: spy)
        do { _ = try await provider.loadInterstitial(placement: placement(.interstitial), requestID: RequestID()); Issue.record("Expected no fill") }
        catch let error as AdFailure { #expect(error.kind == .noFill); #expect(error.code == "1"); #expect(error.providerID == provider.id) }
        for (source, expected) in [(GoogleAdsError.Kind.network, AdFailure.Kind.network), (.invalidRequest, .invalidConfiguration), (.presentation, .presentation)] {
            #expect(AdMobErrorMapper.map(GoogleAdsError(kind: source, code: 3), providerID: provider.id).kind == expected)
        }
    }
    @Test func interstitialIsSingleUseWithOneTerminalCallback() async throws {
        let spy = GoogleAdsSpy(); let clock = ManualAdClock(now: 12)
        let provider = AdMobProvider(configuration: try configuration(), clock: clock, facade: spy)
        let handle = try await provider.loadInterstitial(placement: placement(.interstitial), requestID: RequestID())
        #expect(handle.expiresAt == 3612)
        let controller = UIViewController()
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844)); window.rootViewController = controller; window.isHidden = false
        defer { window.isHidden = true }
        var events: [ProviderInterstitialEvent] = []
        let token = handle.observe { events.append($0) }
        let retainedCallback = spy.interstitial.event
        handle.present(from: controller); handle.present(from: controller)
        #expect(spy.interstitial.presentationCount == 1)
        retainedCallback?(.impression)
        retainedCallback?(.dismissed); retainedCallback?(.dismissed)
        #expect(events == [.presentationStarted, .impression, .dismissed])
        #expect(spy.interstitial.disposalCount == 1)
        #expect(!handle.canPresent(from: controller))
        token.cancel()
    }
}
