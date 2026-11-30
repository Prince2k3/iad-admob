import Foundation
import UIKit
import AdCore
import AdRuntime

@MainActor final class AdMobRewarded: ProviderRewarded {
    let expiresAt: TimeInterval
    private var ad: (any GoogleRewarded)?
    private let providerID: ProviderID
    private let clock: any AdClock
    private var invoked = false
    private var terminal = false
    private var started = false
    private var earned = false
    private var observers: [UUID: @MainActor (ProviderRewardedEvent) -> Void] = [:]
    init(ad: any GoogleRewarded, providerID: ProviderID, expiresAt: TimeInterval, clock: any AdClock) {
        self.ad = ad; self.providerID = providerID; self.expiresAt = expiresAt; self.clock = clock
        ad.event = { [weak self] event in self?.receive(event) }
    }
    func canPresent(from presenter: UIViewController) -> Bool {
        guard !invoked, !terminal, clock.now < expiresAt, presenter.viewIfLoaded?.window != nil,
              presenter.presentedViewController == nil, let ad else { return false }
        return ad.canPresent(from: presenter)
    }
    func observe(_ callback: @escaping @MainActor (ProviderRewardedEvent) -> Void) -> AdSubscription {
        guard !terminal else { return AdSubscription {} }
        let id = UUID(); observers[id] = callback
        return AdSubscription { [weak self] in self?.observers[id] = nil }
    }
    func present(from presenter: UIViewController) {
        guard !terminal, !invoked else { return }
        guard canPresent(from: presenter), let ad else {
            finish(.failedToPresent(AdFailure(kind: .presentation, message: "AdMob cannot present from this controller", providerID: providerID))); return
        }
        invoked = true
        ad.present(from: presenter)
    }
    func dispose() {
        guard !terminal else { return }
        terminal = true; ad?.dispose(); ad = nil; observers.removeAll()
    }
    private func receive(_ event: GoogleRewardedEvent) {
        guard !terminal, invoked else { return }
        switch event {
        case .presentationStarted: guard !started else { return }; started = true; emit(.presentationStarted)
        case let .earned(reward): guard !earned else { return }; earned = true; emit(.rewardEarned(reward))
        case .impression: emit(.impression)
        case .clicked: emit(.clicked)
        case .dismissed: finish(.dismissed)
        case let .failed(error): finish(.failedToPresent(AdMobErrorMapper.map(error, providerID: providerID)))
        }
    }
    private func finish(_ event: ProviderRewardedEvent) {
        guard !terminal else { return }
        terminal = true
        ad?.dispose(); ad = nil
        emit(event); observers.removeAll()
    }
    private func emit(_ event: ProviderRewardedEvent) {
        let snapshot = observers
        for (id, callback) in snapshot where observers[id] != nil { callback(event) }
    }
}
