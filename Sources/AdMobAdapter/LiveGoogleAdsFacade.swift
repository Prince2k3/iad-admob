import Foundation
import UIKit
import GoogleMobileAds
import AdCore

/// The only adapter source that imports Google's SDK. Delegate methods are SDK-annotated MainActor.
@MainActor final class LiveGoogleAdsFacade: GoogleAdsFacade {
    static func bannerSize(layout: GoogleBannerLayout, format: AdCore.AdFormat) -> CGSize {
        cgSize(for: adSize(layout: layout, format: format))
    }
    static func adSize(layout: GoogleBannerLayout, format: AdCore.AdFormat) -> AdSize {
        if format == .standardBanner { return AdSizeBanner }
        if format == .mediumRectangle { return AdSizeMediumRectangle }
        switch (layout.sizing, layout.isLandscape) {
        case (.anchoredAdaptive, false): return portraitAnchoredAdaptiveBanner(width: layout.width)
        case (.anchoredAdaptive, true): return landscapeAnchoredAdaptiveBanner(width: layout.width)
        case (.largeAnchoredAdaptive, false): return largePortraitAnchoredAdaptiveBanner(width: layout.width)
        case (.largeAnchoredAdaptive, true): return largeLandscapeAnchoredAdaptiveBanner(width: layout.width)
        }
    }
    func configure(_ settings: AdMobConfiguration.RequestSettings) {
        let request = MobileAds.shared.requestConfiguration
        request.testDeviceIdentifiers = settings.testDeviceIDs
        request.maxAdContentRating = settings.maximumContentRating.map { GADMaxAdContentRating(rawValue: $0.rawValue) }
        request.coarseLocationCollectionEnabled = settings.collectsCoarseLocation
        request.ageRestrictedTreatment = switch settings.ageTreatment {
        case .unspecified: .unspecified
        case .child: .child
        case .teen: .teen
        }
        request.publisherPrivacyPersonalizationState = switch settings.personalization {
        case .unspecified: .default
        case .enabled: .enabled
        case .disabled: .disabled
        }
    }
    func start() async {
        await withCheckedContinuation { continuation in
            MobileAds.shared.start { _ in continuation.resume() }
        }
    }
    func makeBanner(adUnitID: String, format: AdCore.AdFormat, root: UIViewController) -> any GoogleBanner {
        LiveGoogleBanner(adUnitID: adUnitID, format: format, root: root)
    }
    func loadInterstitial(adUnitID: String) async throws -> any GoogleInterstitial {
        do {
            let ad = try await InterstitialAd.load(with: adUnitID, request: Request())
            return LiveGoogleInterstitial(ad: ad)
        } catch { throw googleError(error) }
    }
    func loadRewarded(adUnitID: String) async throws -> any GoogleRewarded {
        do {
            let ad = try await RewardedAd.load(with: adUnitID, request: Request())
            return LiveGoogleRewarded(ad: ad)
        } catch { throw googleError(error) }
    }

}

private func googleError(_ error: any Error, presenting: Bool = false) -> GoogleAdsError {
    let error = error as NSError
    let kind: GoogleAdsError.Kind
    if presenting { kind = .presentation }
    else if error.domain == NSURLErrorDomain { kind = .network }
    else {
        switch error.code {
        case 0: kind = .invalidRequest
        case 1: kind = .noFill
        case 2: kind = .network
        default: kind = .other
        }
    }
    return GoogleAdsError(kind: kind, code: error.code)
}

@MainActor final class LiveGoogleBanner: NSObject, GoogleBanner, BannerViewDelegate {
    var event: (@MainActor (GoogleBannerEvent) -> Void)?
    private let banner: BannerView
    private weak var root: UIViewController?
    private let format: AdCore.AdFormat
    private var disposed = false
    private var visible = false
    init(adUnitID: String, format: AdCore.AdFormat, root: UIViewController, banner: BannerView = BannerView()) {
        self.banner = banner
        self.root = root; self.format = format
        super.init()
        banner.adUnitID = adUnitID; banner.rootViewController = root; banner.delegate = self
    }
    func load(layout: GoogleBannerLayout) {
        guard !disposed else { return }
        banner.adSize = LiveGoogleAdsFacade.adSize(layout: layout, format: format)
        banner.load(Request())
    }
    func setVisible(_ visible: Bool) {
        guard !disposed else { return }
        self.visible = visible
        if visible, let root, banner.superview == nil {
            root.view.addSubview(banner)
            banner.translatesAutoresizingMaskIntoConstraints = false
            NSLayoutConstraint.activate([
                banner.centerXAnchor.constraint(equalTo: root.view.centerXAnchor),
                banner.centerYAnchor.constraint(equalTo: root.view.centerYAnchor)
            ])
        } else if !visible { banner.removeFromSuperview() }
    }
    func dispose() {
        guard !disposed else { return }; disposed = true
        banner.delegate = nil; banner.rootViewController = nil; banner.removeFromSuperview(); event = nil
    }
    func bannerViewDidReceiveAd(_ bannerView: BannerView) {
        guard !disposed else { return }
        event?(.received(size: cgSize(for: bannerView.adSize), creativeID: bannerView.responseInfo?.responseIdentifier ?? UUID().uuidString))
    }
    func bannerView(_ bannerView: BannerView, didFailToReceiveAdWithError error: any Error) { event?(.failed(googleError(error))) }
    func bannerViewDidRecordImpression(_ bannerView: BannerView) { event?(.impression) }
    func bannerViewDidRecordClick(_ bannerView: BannerView) { event?(.clicked) }
    func bannerViewWillPresentScreen(_ bannerView: BannerView) { event?(.interactionBegan) }
    func bannerViewDidDismissScreen(_ bannerView: BannerView) { event?(.interactionEnded) }
}

@MainActor private final class LiveGoogleInterstitial: NSObject, GoogleInterstitial, FullScreenContentDelegate {
    var event: (@MainActor (GoogleInterstitialEvent) -> Void)?
    private var ad: InterstitialAd?
    init(ad: InterstitialAd) { self.ad = ad; super.init(); ad.fullScreenContentDelegate = self }
    func canPresent(from presenter: UIViewController) -> Bool {
        guard let ad else { return false }
        do { try ad.canPresent(from: presenter); return true } catch { return false }
    }
    func present(from presenter: UIViewController) { ad?.present(from: presenter) }
    func dispose() { ad?.fullScreenContentDelegate = nil; ad = nil; event = nil }
    func adWillPresentFullScreenContent(_ ad: any FullScreenPresentingAd) { event?(.presentationStarted) }
    func adDidDismissFullScreenContent(_ ad: any FullScreenPresentingAd) { event?(.dismissed) }
    func ad(_ ad: any FullScreenPresentingAd, didFailToPresentFullScreenContentWithError error: any Error) { event?(.failed(googleError(error, presenting: true))) }
    func adDidRecordImpression(_ ad: any FullScreenPresentingAd) { event?(.impression) }
    func adDidRecordClick(_ ad: any FullScreenPresentingAd) { event?(.clicked) }
}

@MainActor private final class LiveGoogleRewarded: NSObject, GoogleRewarded, FullScreenContentDelegate {
    var event: (@MainActor (GoogleRewardedEvent) -> Void)?
    private var ad: RewardedAd?
    init(ad: RewardedAd) { self.ad = ad; super.init(); ad.fullScreenContentDelegate = self }
    func canPresent(from presenter: UIViewController) -> Bool {
        guard let ad else { return false }
        do { try ad.canPresent(from: presenter); return true } catch { return false }
    }
    func present(from presenter: UIViewController) {
        guard let ad else { return }
        ad.present(from: presenter) { [weak self, weak ad] in
            guard let self, let ad, self.ad === ad else { return }
            let reward = AdCore.AdReward(amount: ad.adReward.amount.decimalValue, type: ad.adReward.type)
            self.event?(.earned(reward))
        }
    }
    func dispose() { ad?.fullScreenContentDelegate = nil; ad = nil; event = nil }
    func adWillPresentFullScreenContent(_ ad: any FullScreenPresentingAd) { event?(.presentationStarted) }
    func adDidDismissFullScreenContent(_ ad: any FullScreenPresentingAd) { event?(.dismissed) }
    func ad(_ ad: any FullScreenPresentingAd, didFailToPresentFullScreenContentWithError error: any Error) { event?(.failed(googleError(error, presenting: true))) }
    func adDidRecordImpression(_ ad: any FullScreenPresentingAd) { event?(.impression) }
    func adDidRecordClick(_ ad: any FullScreenPresentingAd) { event?(.clicked) }
}
