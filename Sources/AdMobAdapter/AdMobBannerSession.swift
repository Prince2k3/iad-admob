import Foundation
import UIKit
import AdCore
import AdRuntime

@MainActor final class AdMobBannerSession: ProviderBannerSession {
    private let controller = BannerAttachmentController()
    var viewController: UIViewController { controller }
    private let sizing: AdMobConfiguration.BannerSizing
    private let orientationResolver: @MainActor (UIWindowScene) -> Bool?
    private var pendingWidth: CGFloat?
    private var loadedLayout: GoogleBannerLayout?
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
    init(adUnitID: String, placement: AdPlacement, providerID: ProviderID, facade: any GoogleAdsFacade,
         sizing: AdMobConfiguration.BannerSizing = .largeAnchoredAdaptive,
         orientationResolver: @escaping @MainActor (UIWindowScene) -> Bool? = { scene in
             let orientation = scene.effectiveGeometry.interfaceOrientation
             if orientation.isLandscape { return true }
             if orientation.isPortrait { return false }
             return nil
         }) {
        self.adUnitID = adUnitID; self.placement = placement; self.providerID = providerID; self.facade = facade
        self.sizing = sizing; self.orientationResolver = orientationResolver
        controller.attached = { [weak self] in self?.flushPendingLoad() }
    }
    func observe(_ callback: @escaping @MainActor (ProviderBannerEvent) -> Void) -> AdSubscription {
        guard !disposed else { return AdSubscription {} }
        let id = UUID(); observers[id] = callback
        return AdSubscription { [weak self] in self?.observers[id] = nil }
    }
    func load(width: CGFloat, requestID: RequestID) {
        guard !disposed, width.isFinite, placement.format.fits(availableWidth: floor(width)), floor(width) > 0 else { return }
        pendingWidth = floor(width)
        flushPendingLoad()
    }
    private func currentOrientation() -> Bool? {
        guard let scene = controller.viewIfLoaded?.window?.windowScene else { return nil }
        return orientationResolver(scene)
    }
    private func flushPendingLoad() {
        guard !disposed, let width = pendingWidth else { return }
        let isLandscape: Bool
        if placement.format == .adaptiveBanner {
            guard let orientation = currentOrientation() else { return }
            isLandscape = orientation
        } else { isLandscape = false }
        let requestWidth: CGFloat = placement.format == .standardBanner ? 320 : width
        let layout = GoogleBannerLayout(width: requestWidth, isLandscape: isLandscape, sizing: sizing)
        pendingWidth = nil
        guard layout != loadedLayout else { return }
        banner?.dispose()
        generation = UUID(); let generation = generation
        cycle = nil; creativeID = nil
        let banner = facade.makeBanner(adUnitID: adUnitID, format: placement.format, root: viewController)
        self.banner = banner
        loadedLayout = layout
        banner.event = { [weak self] event in
            guard let self, !self.disposed, self.generation == generation else { return }
            self.receive(event)
        }
        banner.setVisible(visible)
        guard !disposed, self.generation == generation else { return }
        banner.load(layout: layout)
    }
    func updateVisibility(_ isVisible: Bool) { guard !disposed else { return }; visible = isVisible; banner?.setVisible(isVisible) }
    func requiresReload(previousWidth: CGFloat, newWidth: CGFloat) -> Bool {
        guard !disposed, placement.format == .adaptiveBanner, newWidth.isFinite, floor(newWidth) > 0 else { return false }
        let baseline = loadedLayout?.width ?? pendingWidth ?? floor(previousWidth)
        if baseline != floor(newWidth) { return true }
        guard let loadedLayout, let isLandscape = currentOrientation() else { return false }
        return loadedLayout.isLandscape != isLandscape
    }
    func dispose() {
        guard !disposed else { return }
        disposed = true; generation = UUID(); pendingWidth = nil; loadedLayout = nil
        controller.attached = nil
        banner?.dispose(); banner = nil; observers.removeAll(); cycle = nil
    }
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

/// Attachment wakes only a deferred first request. Rotation reloads are driven by the runtime host's width update.
@MainActor private final class BannerAttachmentController: UIViewController {
    var attached: (@MainActor () -> Void)?
    override func loadView() {
        let view = BannerAttachmentView()
        view.attached = { [weak self] in self?.attached?() }
        self.view = view
    }
    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        attached?()
    }
    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        attached?()
    }
    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        attached?()
    }
}
@MainActor private final class BannerAttachmentView: UIView {
    var attached: (@MainActor () -> Void)?
    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window?.windowScene != nil { attached?() }
    }
}
