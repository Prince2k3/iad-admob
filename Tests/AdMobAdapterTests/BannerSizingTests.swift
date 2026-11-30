import UIKit
import Testing
import GoogleMobileAds
import AdCore
import AdRuntime
@testable import AdMobAdapter

@Suite(.serialized) @MainActor struct BannerSizingTests {
    let placement = AdPlacement(id: PlacementID("banner"), format: .adaptiveBanner, route: AdRoute(providerIDs: [ProviderID("admob")]))

    @Test func configurationDefaultsAndExplicitCompact() throws {
        #expect(try AdMobConfiguration(adUnitIDs: [placement.id: "unit"]).bannerSizing == .largeAnchoredAdaptive)
        #expect(try AdMobConfiguration(adUnitIDs: [placement.id: "unit"], bannerSizing: .anchoredAdaptive).bannerSizing == .anchoredAdaptive)
    }

    @Test func preflightMatchesExplicitSDKHelpers() {
        for landscape in [false, true] {
            for width: CGFloat in [320, 390.75, 768] {
                let normalized = floor(width)
                let compact = landscape ? landscapeAnchoredAdaptiveBanner(width: normalized) : portraitAnchoredAdaptiveBanner(width: normalized)
                let large = landscape ? largeLandscapeAnchoredAdaptiveBanner(width: normalized) : largePortraitAnchoredAdaptiveBanner(width: normalized)
                #expect(AdMobProvider.bannerSize(width: width, isLandscape: landscape, sizing: .anchoredAdaptive) == cgSize(for: compact))
                #expect(AdMobProvider.bannerSize(width: width, isLandscape: landscape) == cgSize(for: large))
            }
        }
        for width: CGFloat in [0, -1, .nan, .infinity, -.infinity, 0.9] {
            #expect(AdMobProvider.bannerSize(width: width, isLandscape: false) == .zero)
        }
    }

    @Test func liveLoadRetainsSDKAdaptiveSizeAndReportsSameReadySize() throws {
        for landscape in [false, true] {
            for sizing: AdMobConfiguration.BannerSizing in [.anchoredAdaptive, .largeAnchoredAdaptive] {
                let sdkView = RequestCapturingBannerView()
                let banner = LiveGoogleBanner(adUnitID: "unit", format: .adaptiveBanner, root: UIViewController(), banner: sdkView)
                let layout = try #require(GoogleBannerLayout(validatingWidth: 390.75, isLandscape: landscape, sizing: sizing))
                let expected: AdSize
                switch (sizing, landscape) {
                case (.anchoredAdaptive, false): expected = portraitAnchoredAdaptiveBanner(width: 390)
                case (.anchoredAdaptive, true): expected = landscapeAnchoredAdaptiveBanner(width: 390)
                case (.largeAnchoredAdaptive, false): expected = largePortraitAnchoredAdaptiveBanner(width: 390)
                case (.largeAnchoredAdaptive, true): expected = largeLandscapeAnchoredAdaptiveBanner(width: 390)
                }
                var readySize = CGSize.zero
                banner.event = { if case let .received(size, _) = $0 { readySize = size } }
                banner.load(layout: layout)
                #expect(sdkView.requestCount == 1)
                #expect(isAdSizeEqualToSize(size1: sdkView.adSize, size2: expected))
                banner.bannerViewDidReceiveAd(sdkView)
                #expect(readySize == AdMobProvider.bannerSize(width: 390.75, isLandscape: landscape, sizing: sizing))
                banner.dispose()
            }
        }
    }

    @Test func pendingWaitsForKnownOwnSceneThenUsesLatestWidth() throws {
        let spy = GoogleAdsSpy()
        var orientation: Bool? = nil
        let session = AdMobBannerSession(adUnitID: "unit", placement: placement, providerID: ProviderID("admob"), facade: spy, sizing: .anchoredAdaptive, orientationResolver: { _ in orientation })
        session.load(width: 320, requestID: RequestID())
        session.load(width: 390.9, requestID: RequestID())
        #expect(spy.banners.isEmpty)
        let window = try attach(session.viewController)
        defer { window.isHidden = true; window.rootViewController = nil }
        #expect(spy.banners.isEmpty)
        orientation = false
        session.viewController.viewDidLayoutSubviews()
        let banner = try #require(spy.banners.first)
        #expect(banner.layouts == [GoogleBannerLayout(width: 390, isLandscape: false, sizing: .anchoredAdaptive)])
        session.viewController.viewWillAppear(false)
        session.updateVisibility(true); session.updateVisibility(false)
        session.viewController.view.layoutIfNeeded()
        #expect(spy.banners.count == 1)
        #expect(!session.requiresReload(previousWidth: 390, newWidth: 390.9))
        orientation = true
        #expect(session.requiresReload(previousWidth: 390, newWidth: 390))
        session.dispose()
    }

    @Test func invalidWidthsNeverCreateSDKObjectsAndDefaultIsForwarded() throws {
        let spy = GoogleAdsSpy()
        let provider = AdMobProvider(configuration: try AdMobConfiguration(adUnitIDs: [placement.id: "unit"]), facade: spy)
        let session = try provider.makeBanner(placement: placement)
        let window = try attach(session.viewController)
        defer { window.isHidden = true; window.rootViewController = nil }
        for width: CGFloat in [0, -1, .nan, .infinity, -.infinity, 0.9] {
            session.load(width: width, requestID: RequestID())
        }
        #expect(spy.banners.isEmpty)
        session.load(width: 390.75, requestID: RequestID())
        #expect(spy.banners.first?.layouts.first?.sizing == .largeAnchoredAdaptive)
        #expect(spy.banners.first?.widths == [390])
        session.dispose()
    }

    @Test func detachedPendingOnlyLoadsWhenReattachedToScene() throws {
        let spy = GoogleAdsSpy()
        var orientation: Bool? = nil
        let session = AdMobBannerSession(adUnitID: "unit", placement: placement, providerID: ProviderID("admob"), facade: spy, orientationResolver: { _ in orientation })
        session.load(width: 320, requestID: RequestID())
        let window = try attach(session.viewController)
        defer { window.isHidden = true; window.rootViewController = nil }
        session.viewController.willMove(toParent: nil)
        session.viewController.view.removeFromSuperview()
        session.viewController.removeFromParent()
        window.rootViewController = nil
        orientation = true
        session.viewController.viewDidLayoutSubviews()
        #expect(spy.banners.isEmpty)
        session.load(width: 400.5, requestID: RequestID())
        window.rootViewController = session.viewController
        window.makeKeyAndVisible(); window.layoutIfNeeded()
        #expect(spy.banners.first?.layouts == [GoogleBannerLayout(width: 400, isLandscape: true, sizing: .largeAnchoredAdaptive)])
        for _ in 0..<5 { session.viewController.viewDidLayoutSubviews() }
        #expect(spy.banners.count == 1)
        session.dispose()
    }

    @Test func reentrantDisposalRejectsRefreshAndRemainingObservers() throws {
        let spy = GoogleAdsSpy()
        let session = AdMobBannerSession(adUnitID: "unit", placement: placement, providerID: ProviderID("admob"), facade: spy)
        let window = try attach(session.viewController)
        defer { window.isHidden = true; window.rootViewController = nil }
        session.load(width: 320, requestID: RequestID())
        let banner = try #require(spy.banners.first)
        var readyCount = 0
        let first = session.observe { event in
            if case .contentInvalidated = event { session.dispose() }
            if case .ready = event { readyCount += 1 }
        }
        let second = session.observe { event in
            if case .contentInvalidated = event { session.dispose() }
            if case .ready = event { readyCount += 1 }
        }
        banner.event?(.received(size: CGSize(width: 320, height: 50), creativeID: "one"))
        let stale = banner.event
        banner.event?(.received(size: CGSize(width: 320, height: 50), creativeID: "two"))
        stale?(.received(size: CGSize(width: 320, height: 50), creativeID: "three"))
        #expect(readyCount == 2)
        #expect(banner.disposalCount == 1)
        first.cancel(); second.cancel()
    }

    @Test func disposedPendingAndDetachedControllersCannotLoad() throws {
        let spy = GoogleAdsSpy()
        let session = AdMobBannerSession(adUnitID: "unit", placement: placement, providerID: ProviderID("admob"), facade: spy)
        session.load(width: 320, requestID: RequestID())
        session.dispose()
        let window = try attach(session.viewController)
        defer { window.isHidden = true; window.rootViewController = nil }
        session.viewController.viewWillAppear(false)
        #expect(spy.banners.isEmpty)
    }

    @Test func compactForwardingReadySizeAndMediumRectangle() throws {
        let spy = GoogleAdsSpy()
        let provider = AdMobProvider(configuration: try AdMobConfiguration(adUnitIDs: [placement.id: "unit"], bannerSizing: .anchoredAdaptive), facade: spy)
        let session = try provider.makeBanner(placement: placement)
        let window = try attach(session.viewController)
        defer { window.isHidden = true; window.rootViewController = nil }
        var readySize = CGSize.zero
        let token = session.observe { if case let .ready(size, _) = $0 { readySize = size } }
        session.load(width: 390.9, requestID: RequestID())
        let banner = try #require(spy.banners.first)
        let layout = try #require(banner.layouts.first)
        #expect(layout.sizing == .anchoredAdaptive)
        let size = LiveGoogleAdsFacade.bannerSize(layout: layout, format: .adaptiveBanner)
        #expect(size == AdMobProvider.bannerSize(width: 390.9, isLandscape: layout.isLandscape, sizing: .anchoredAdaptive))
        banner.event?(.received(size: size, creativeID: "one"))
        #expect(readySize == size)
        session.dispose(); token.cancel()
        let rectangle = AdPlacement(id: placement.id, format: .mediumRectangle, route: placement.route)
        let rectangleSession = try provider.makeBanner(placement: rectangle)
        rectangleSession.load(width: 400, requestID: RequestID())
        let rectangleLayout = try #require(spy.banners.last?.layouts.first)
        #expect(LiveGoogleAdsFacade.bannerSize(layout: rectangleLayout, format: .mediumRectangle) == CGSize(width: 300, height: 250))
        #expect(!rectangleSession.requiresReload(previousWidth: 400, newWidth: 500))
        rectangleSession.dispose()
    }

    private func attach(_ controller: UIViewController) throws -> UIWindow {
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        let parent = UIViewController()
        window.rootViewController = parent
        window.makeKeyAndVisible()
        parent.addChild(controller)
        controller.view.frame = CGRect(x: 0, y: 0, width: 390, height: 0)
        parent.view.addSubview(controller.view)
        controller.didMove(toParent: parent)
        window.layoutIfNeeded()
        #expect(controller.view.bounds.height == 0)
        return window
    }
}

@MainActor private final class RequestCapturingBannerView: BannerView {
    var requestCount = 0
    override func load(_ request: Request?) { requestCount += 1 }
}
