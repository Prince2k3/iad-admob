import Foundation
import UIKit
import Testing
import AdCore
import AdRuntime
import AdTesting
@testable import AdMobAdapter

@Suite @MainActor struct RewardedTests {
    let id = PlacementID("reward")
    func placement(_ format: AdFormat = .rewarded) -> AdPlacement {
        AdPlacement(id: id, format: format, route: AdRoute(providerIDs: [ProviderID("admob")]))
    }
    func provider(_ spy: GoogleAdsSpy, clock: any AdClock = SystemAdClock()) throws -> AdMobProvider {
        AdMobProvider(configuration: try AdMobConfiguration(adUnitIDs: [id: "reward-unit"]), clock: clock, facade: spy)
    }
    func window() -> (UIWindow, UIViewController) {
        let controller = UIViewController()
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
        window.rootViewController = controller; window.isHidden = false
        return (window, controller)
    }
    @Test func mappingValidatedBeforeStartupAndFormatsRejected() async throws {
        let spy = GoogleAdsSpy(); let provider = try provider(spy)
        let missing = AdPlacement(id: PlacementID("missing"), format: .rewarded, route: AdRoute(providerIDs: [provider.id]))
        #expect(throws: AdFailure.self) { try AdClient(placements: [missing], providers: [provider]) }
        #expect(throws: AdFailure.self) { try provider.makeBanner(placement: placement()) }
        do { _ = try await provider.loadRewarded(placement: placement(.interstitial), requestID: RequestID()); Issue.record("Expected format rejection") }
        catch let failure as AdFailure { #expect(failure.kind == .invalidConfiguration) }
        #expect(spy.calls.isEmpty)
        _ = try await provider.loadRewarded(placement: placement(), requestID: RequestID())
        #expect(spy.rewardedUnits == ["reward-unit"])
    }
    @Test func rewardIsOnceBeforeDismissalAndHandleIsSingleUse() async throws {
        let spy = GoogleAdsSpy(); let handle = try await provider(spy).loadRewarded(placement: placement(), requestID: RequestID())
        let (window, controller) = window(); defer { window.isHidden = true }
        var events: [ProviderRewardedEvent] = []
        let token = handle.observe { events.append($0) }
        let callback = spy.rewarded.event
        let reward = AdReward(amount: Decimal(string: "2.5")!, type: "coins")
        callback?(.earned(reward)); callback?(.dismissed); callback?(.presentationStarted)
        #expect(events.isEmpty)
        handle.present(from: controller); handle.present(from: controller)
        callback?(.presentationStarted); callback?(.impression); callback?(.clicked)
        callback?(.earned(reward)); callback?(.earned(reward)); callback?(.dismissed)
        callback?(.earned(reward)); callback?(.dismissed)
        #expect(events == [.presentationStarted, .impression, .clicked, .rewardEarned(reward), .dismissed])
        #expect(spy.rewarded.presentationCount == 1)
        #expect(spy.rewarded.disposalCount == 1)
        #expect(!handle.canPresent(from: controller))
        handle.dispose(); token.cancel()
        #expect(spy.rewarded.disposalCount == 1)
    }
    @Test func earnedGuardPrecedesObserverReentry() async throws {
        let spy = GoogleAdsSpy(); let handle = try await provider(spy).loadRewarded(placement: placement(), requestID: RequestID())
        let (window, controller) = window(); defer { window.isHidden = true }
        let reward = AdReward(amount: 1, type: "coin")
        let callback = spy.rewarded.event
        var receipts = 0
        let token = handle.observe { event in
            if case .rewardEarned = event {
                receipts += 1
                if receipts == 1 { callback?(.earned(reward)) }
                handle.dispose()
            }
        }
        handle.present(from: controller); callback?(.earned(reward)); callback?(.dismissed)
        #expect(receipts == 1); #expect(spy.rewarded.disposalCount == 1)
        token.cancel()
    }
    @Test func dismissalDoesNotEarnReward() async throws {
        let spy = GoogleAdsSpy(); let handle = try await provider(spy).loadRewarded(placement: placement(), requestID: RequestID())
        let (window, controller) = window(); defer { window.isHidden = true }
        var events: [ProviderRewardedEvent] = []; let token = handle.observe { events.append($0) }
        handle.present(from: controller); spy.rewarded.event?(.dismissed)
        #expect(events == [.presentationStarted, .dismissed]); token.cancel()
    }
    @Test func failureIsTerminalWithoutReward() async throws {
        let spy = GoogleAdsSpy(); let provider = try provider(spy)
        let handle = try await provider.loadRewarded(placement: placement(), requestID: RequestID())
        let (window, controller) = window(); defer { window.isHidden = true }
        var events: [ProviderRewardedEvent] = []; let token = handle.observe { events.append($0) }
        let callback = spy.rewarded.event
        handle.present(from: controller)
        let error = GoogleAdsError(kind: .presentation, code: 9)
        callback?(.failed(error)); callback?(.earned(AdReward(amount: 1, type: "coin"))); callback?(.dismissed)
        #expect(events == [.presentationStarted, .failedToPresent(AdMobErrorMapper.map(error, providerID: provider.id))])
        #expect(spy.rewarded.disposalCount == 1); token.cancel()
    }
    @Test func expiryUsesRequestStart() async throws {
        let spy = GoogleAdsSpy(); let clock = ManualAdClock(now: 12)
        spy.rewardedLoad = { clock.advance(by: .seconds(30)) }
        let handle = try await provider(spy, clock: clock).loadRewarded(placement: placement(), requestID: RequestID())
        #expect(handle.expiresAt == 3612)
        let (window, controller) = window(); defer { window.isHidden = true }
        #expect(handle.canPresent(from: controller)); clock.advance(by: .seconds(3570))
        #expect(!handle.canPresent(from: controller))
        var events: [ProviderRewardedEvent] = []; let token = handle.observe { events.append($0) }
        handle.present(from: controller)
        #expect(spy.rewarded.presentationCount == 0)
        #expect(spy.rewarded.disposalCount == 1)
        #expect(events.count == 1)
        if case .failedToPresent = events.first {} else { Issue.record("Expected presentation failure") }
        token.cancel()
    }
    @Test func disposalIgnoresRetainedCallbacks() async throws {
        let spy = GoogleAdsSpy(); let handle = try await provider(spy).loadRewarded(placement: placement(), requestID: RequestID())
        var events: [ProviderRewardedEvent] = []; let token = handle.observe { events.append($0) }
        let callback = spy.rewarded.event
        handle.dispose(); handle.dispose()
        callback?(.earned(AdReward(amount: 1, type: "coin"))); callback?(.dismissed)
        #expect(events.isEmpty); #expect(spy.rewarded.disposalCount == 1); token.cancel()
    }
    @Test func cancellationDisposesLoadedHandle() async throws {
        let spy = GoogleAdsSpy(); let provider = try provider(spy)
        let task = Task { @MainActor in
            withUnsafeCurrentTask { $0?.cancel() }
            return try await provider.loadRewarded(placement: placement(), requestID: RequestID())
        }
        do { _ = try await task.value; Issue.record("Expected cancellation") }
        catch let failure as AdFailure { #expect(failure.kind == .cancelled) }
        #expect(spy.rewarded.disposalCount == 1)
    }
    @Test func loadFailureIsNormalized() async throws {
        let spy = GoogleAdsSpy(); spy.loadFailure = GoogleAdsError(kind: .noFill, code: 1)
        let provider = try provider(spy)
        do { _ = try await provider.loadRewarded(placement: placement(), requestID: RequestID()); Issue.record("Expected no fill") }
        catch let failure as AdFailure { #expect(failure.kind == .noFill); #expect(failure.code == "1"); #expect(failure.providerID == provider.id) }
    }
}
