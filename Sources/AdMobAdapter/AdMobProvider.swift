import Foundation
import UIKit
import AdCore
import AdRuntime

@MainActor public final class AdMobProvider: BannerProviding, InterstitialProviding, RewardedProviding, PlacementValidating {
    public let id: ProviderID
    public let capabilities = ProviderCapabilities(formats: Set(AdFormat.allCases), bannerRefreshOwnership: .provider, presentationConcurrency: .application)
    private let configuration: AdMobConfiguration
    private let facade: any GoogleAdsFacade
    private let clock: any AdClock
    private let initialization: GoogleAdsInitializationCoordinator

    public convenience init(configuration: AdMobConfiguration, id: ProviderID = ProviderID("admob"), clock: any AdClock = SystemAdClock()) {
        self.init(configuration: configuration, id: id, clock: clock, facade: LiveGoogleAdsFacade(), initialization: .shared)
    }
    init(configuration: AdMobConfiguration, id: ProviderID = ProviderID("admob"), clock: any AdClock = SystemAdClock(), facade: any GoogleAdsFacade,
         initialization: GoogleAdsInitializationCoordinator = GoogleAdsInitializationCoordinator()) {
        self.configuration = configuration; self.id = id; self.clock = clock; self.facade = facade; self.initialization = initialization
    }
    /// Measures the adaptive request for the host's orientation and available width.
    public static func bannerSize(width: CGFloat, isLandscape: Bool, sizing: AdMobConfiguration.BannerSizing = .largeAnchoredAdaptive) -> CGSize {
        guard let layout = GoogleBannerLayout(validatingWidth: width, isLandscape: isLandscape, sizing: sizing) else { return .zero }
        return LiveGoogleAdsFacade.bannerSize(layout: layout, format: .adaptiveBanner)
    }
    public func initialize() async throws {
        try await initialization.initialize(settings: configuration.requestSettings, facade: facade, providerID: id)
    }
    private func adUnitID(_ placement: AdPlacement) throws -> String {
        guard let value = configuration.adUnitIDs[placement.id] else {
            throw AdFailure(kind: .invalidConfiguration, message: "No AdMob ad unit configured for placement", providerID: id)
        }
        return value
    }
    public func validate(placement: AdPlacement) throws {
        guard capabilities.formats.contains(placement.format) else {
            throw AdFailure(kind: .invalidConfiguration, message: "Unsupported AdMob format", providerID: id)
        }
        _ = try adUnitID(placement)
    }
    public func makeBanner(placement: AdPlacement) throws -> any ProviderBannerSession {
        guard placement.format == .adaptiveBanner || placement.format == .standardBanner || placement.format == .mediumRectangle else {
            throw AdFailure(kind: .invalidConfiguration, message: "Expected a banner placement", providerID: id)
        }
        return AdMobBannerSession(adUnitID: try adUnitID(placement), placement: placement, providerID: id, facade: facade, sizing: configuration.bannerSizing)
    }
    public func loadInterstitial(placement: AdPlacement, requestID: RequestID) async throws -> any ProviderInterstitial {
        guard placement.format == .interstitial else {
            throw AdFailure(kind: .invalidConfiguration, message: "Expected an interstitial placement", providerID: id)
        }
        let unit = try adUnitID(placement)
        let started = clock.now
        do {
            let ad = try await facade.loadInterstitial(adUnitID: unit)
            if Task.isCancelled { ad.dispose(); throw CancellationError() }
            return AdMobInterstitial(ad: ad, providerID: id, expiresAt: started + 3600, clock: clock)
        } catch { throw AdMobErrorMapper.map(error, providerID: id) }
    }
    public func loadRewarded(placement: AdPlacement, requestID: RequestID) async throws -> any ProviderRewarded {
        guard placement.format == .rewarded else {
            throw AdFailure(kind: .invalidConfiguration, message: "Expected a rewarded placement", providerID: id)
        }
        let unit = try adUnitID(placement)
        let started = clock.now
        do {
            let ad = try await facade.loadRewarded(adUnitID: unit)
            if Task.isCancelled { ad.dispose(); throw CancellationError() }
            return AdMobRewarded(ad: ad, providerID: id, expiresAt: started + 3600, clock: clock)
        } catch { throw AdMobErrorMapper.map(error, providerID: id) }
    }

}
