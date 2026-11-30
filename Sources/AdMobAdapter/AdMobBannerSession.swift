import Foundation
import UIKit
import AdCore
import AdRuntime

@MainActor final class AdMobBannerSession: ProviderBannerSession {
    let viewController = UIViewController()
    private let adUnitID: String
    private let placement: AdPlacement
    private let providerID: ProviderID
    private let facade: any GoogleAdsFacade
    private var banner: (any GoogleBanner)?
    private var disposed = false
    private var visible = false
    private var generation = UUID()
    private var creativeID: String?
    private var cycle: UUID?
    private var observers: [UUID: @MainActor (ProviderBannerEvent) -> Void] = [:]
    init(adUnitID: String, placement: AdPlacement, providerID: ProviderID, facade: any GoogleAdsFacade) {
        self.adUnitID = adUnitID; self.placement = placement; self.providerID = providerID; self.facade = facade
    }
    func observe(_ callback: @escaping @MainActor (ProviderBannerEvent) -> Void) -> AdSubscription {
        guard !disposed else { return AdSubscription {} }
        let id = UUID(); observers[id] = callback
        return AdSubscription { [weak self] in self?.observers[id] = nil }
    }
    func load(width: CGFloat, requestID: RequestID) {
        guard !disposed, placement.format.fits(availableWidth: width) else { return }
        banner?.dispose()
        generation = UUID(); let generation = generation
        cycle = nil; creativeID = nil
        let banner = facade.makeBanner(adUnitID: adUnitID, format: placement.format, root: viewController)
        self.banner = banner
        banner.event = { [weak self] event in
            guard let self, !self.disposed, self.generation == generation else { return }
            self.receive(event)
        }
        banner.setVisible(visible)
        banner.load(width: width)
    }
    func updateVisibility(_ isVisible: Bool) { guard !disposed else { return }; visible = isVisible; banner?.setVisible(isVisible) }
    func requiresReload(previousWidth: CGFloat, newWidth: CGFloat) -> Bool { placement.format == .adaptiveBanner && abs(previousWidth - newWidth) >= 1 }
    func dispose() { guard !disposed else { return }; disposed = true; banner?.dispose(); banner = nil; observers.removeAll(); cycle = nil }
    private func receive(_ event: GoogleBannerEvent) {
        switch event {
        case let .received(size, identity):
            guard identity != creativeID, size.width.isFinite, size.height.isFinite, size.width > 0, size.height > 0 else { return }
            if cycle != nil { emit(.contentInvalidated); guard !disposed else { return } }
            creativeID = identity; let cycle = UUID(); self.cycle = cycle
            emit(.ready(size: size, cycle: cycle))
        case let .failed(error): emit(.failed(AdMobErrorMapper.map(error, providerID: providerID), contentStillValid: cycle != nil))
        case .impression: if let cycle { emit(.impression(cycle: cycle)) }
        case .clicked: emit(.clicked)
        case .interactionBegan: emit(.interactionBegan)
        case .interactionEnded: emit(.interactionEnded)
        }
    }
    private func emit(_ event: ProviderBannerEvent) {
        let snapshot = observers
        for (id, callback) in snapshot where observers[id] != nil { callback(event) }
    }
}
