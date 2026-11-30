import Foundation
import UIKit
import AdCore

struct GoogleAdsError: Error, Sendable {
    enum Kind: Sendable { case noFill, network, invalidRequest, presentation, other }
    let kind: Kind
    let code: Int
}

enum GoogleBannerEvent {
    case received(size: CGSize, creativeID: String)
    case failed(GoogleAdsError)
    case impression, clicked, interactionBegan, interactionEnded
}

enum GoogleInterstitialEvent {
    case presentationStarted, impression, clicked, dismissed
    case failed(GoogleAdsError)
}

enum GoogleRewardedEvent {
    case presentationStarted, impression, clicked, dismissed
    case earned(AdReward)
    case failed(GoogleAdsError)
}

@MainActor protocol GoogleRewarded: AnyObject, Sendable {
    var event: (@MainActor (GoogleRewardedEvent) -> Void)? { get set }
    func canPresent(from presenter: UIViewController) -> Bool
    func present(from presenter: UIViewController)
    func dispose()
}

@MainActor protocol GoogleBanner: AnyObject {
    var event: (@MainActor (GoogleBannerEvent) -> Void)? { get set }
    func load(width: CGFloat)
    func setVisible(_ visible: Bool)
    func dispose()
}

@MainActor protocol GoogleInterstitial: AnyObject, Sendable {
    var event: (@MainActor (GoogleInterstitialEvent) -> Void)? { get set }
    func canPresent(from presenter: UIViewController) -> Bool
    func present(from presenter: UIViewController)
    func dispose()
}

@MainActor protocol GoogleAdsFacade: AnyObject {
    func configure(_ settings: AdMobConfiguration.RequestSettings)
    func start() async
    func makeBanner(adUnitID: String, format: AdFormat, root: UIViewController) -> any GoogleBanner
    func loadInterstitial(adUnitID: String) async throws -> any GoogleInterstitial
    func loadRewarded(adUnitID: String) async throws -> any GoogleRewarded
}
