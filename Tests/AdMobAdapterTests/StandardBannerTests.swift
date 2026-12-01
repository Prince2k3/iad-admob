import UIKit
import Testing
import GoogleMobileAds
import AdCore
import AdRuntime
@testable import AdMobAdapter

@Suite @MainActor struct StandardBannerTests {
    let placement = AdPlacement(id: PlacementID("standard"), format: .standardBanner,
        route: AdRoute(providerIDs: [ProviderID("admob")]))

    @Test func standardUsesExactSDKSizeRegardlessOfAdaptiveSetting() throws {
        for width: CGFloat in [320, 500, 768] {
            for landscape in [false, true] {
                let layout = GoogleBannerLayout(width: width, isLandscape: landscape, sizing: .largeAnchoredAdaptive)
                #expect(isAdSizeEqualToSize(size1: LiveGoogleAdsFacade.adSize(layout: layout, format: .standardBanner), size2: AdSizeBanner))
                #expect(LiveGoogleAdsFacade.bannerSize(layout: layout, format: .standardBanner) == CGSize(width: 320, height: 50))
            }
        }
    }

    @Test func fixedCreativeSurvivesWidthAndVisibilityChanges() throws {
        let spy = GoogleAdsSpy()
        let session = AdMobBannerSession(adUnitID: "unit", placement: placement, providerID: ProviderID("admob"), facade: spy)
        session.load(width: 319, requestID: RequestID())
        #expect(spy.banners.isEmpty)
        session.load(width: 320, requestID: RequestID())
        let first = try #require(spy.banners.first)
        #expect(first.widths == [320])
        #expect(!session.requiresReload(previousWidth: 320, newWidth: 500))
        session.load(width: 500, requestID: RequestID())
        session.updateVisibility(false)
        session.updateVisibility(true)
        #expect(spy.banners.count == 1)
        #expect(first.disposalCount == 0)
        #expect(first.visible)
        session.dispose()
        #expect(first.disposalCount == 1)
    }

    @Test func standardPlacementValidatesWithoutSDKStartup() throws {
        let spy = GoogleAdsSpy()
        let provider = AdMobProvider(configuration: try AdMobConfiguration(adUnitIDs: [placement.id: "unit"]), facade: spy)
        _ = try AdClient(placements: [placement], providers: [provider])
        #expect(spy.calls.isEmpty)
    }
}
