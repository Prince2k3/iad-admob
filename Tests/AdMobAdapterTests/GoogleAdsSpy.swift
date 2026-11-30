import UIKit
import AdCore
@testable import AdMobAdapter

@MainActor final class GoogleAdsSpy: GoogleAdsFacade {
    var calls: [String] = []
    var banners: [BannerSpy] = []
    var interstitial = InterstitialSpy()
    var rewarded = RewardedSpy()
    var rewardedUnits: [String] = []
    var rewardedLoad: (@MainActor () async -> Void)?
    var loadFailure: GoogleAdsError?
    func configure(_ settings: AdMobConfiguration.RequestSettings) { calls.append("configure") }
    func start() async { calls.append("start") }
    func makeBanner(adUnitID: String, format: AdFormat, root: UIViewController) -> any GoogleBanner {
        calls.append("banner"); let banner = BannerSpy(); banners.append(banner); return banner
    }
    func loadInterstitial(adUnitID: String) async throws -> any GoogleInterstitial {
        calls.append("interstitial")
        if let loadFailure { throw loadFailure }; return interstitial
    }
    func loadRewarded(adUnitID: String) async throws -> any GoogleRewarded {
        calls.append("rewarded"); rewardedUnits.append(adUnitID)
        await rewardedLoad?()
        if let loadFailure { throw loadFailure }; return rewarded
    }
}
@MainActor final class BannerSpy: GoogleBanner {
    var event: (@MainActor (GoogleBannerEvent) -> Void)?
    var layouts: [GoogleBannerLayout] = []
    var widths: [CGFloat] { layouts.map(\.width) }
    var visible = false
    var disposalCount = 0
    func load(layout: GoogleBannerLayout) { layouts.append(layout) }
    func setVisible(_ visible: Bool) { self.visible = visible }
    func dispose() { disposalCount += 1; event = nil }
}
@MainActor final class InterstitialSpy: GoogleInterstitial {
    var event: (@MainActor (GoogleInterstitialEvent) -> Void)?
    var presentationCount = 0
    var disposalCount = 0
    func canPresent(from presenter: UIViewController) -> Bool { true }
    func present(from presenter: UIViewController) { presentationCount += 1; event?(.presentationStarted) }
    func dispose() { disposalCount += 1; event = nil }
}

@MainActor final class RewardedSpy: GoogleRewarded {
    var event: (@MainActor (GoogleRewardedEvent) -> Void)?
    var presentationCount = 0
    var disposalCount = 0
    func canPresent(from presenter: UIViewController) -> Bool { true }
    func present(from presenter: UIViewController) { presentationCount += 1; event?(.presentationStarted) }
    func dispose() { disposalCount += 1; event = nil }
}
