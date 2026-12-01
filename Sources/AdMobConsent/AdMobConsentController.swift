import UIKit
import Observation
import AdCore
import AdRuntime
import UserMessagingPlatform

/// Internal SDK seam; tests never invoke the live UMP SDK.
@MainActor protocol AdMobConsentFacade: AnyObject {
    var canRequestAds: Bool { get }
    var privacyOptionsRequired: Bool { get }
    func requestConsentInfoUpdate() async throws
    func loadAndPresentIfRequired(from presenter: UIViewController) async throws
    func presentPrivacyOptions(from presenter: UIViewController) async throws
}

@MainActor final class LiveAdMobConsentFacade: AdMobConsentFacade {
    private let configuration: AdMobConsentConfiguration
    init(configuration: AdMobConsentConfiguration) { self.configuration = configuration }
    func makeRequestParameters() -> RequestParameters {
        let parameters = RequestParameters()
        parameters.isTaggedForUnderAgeOfConsent = configuration.isTaggedForUnderAgeOfConsent
        return parameters
    }
    var canRequestAds: Bool { ConsentInformation.shared.canRequestAds }
    var privacyOptionsRequired: Bool { ConsentInformation.shared.privacyOptionsRequirementStatus == .required }
    func requestConsentInfoUpdate() async throws {
        try await ConsentInformation.shared.requestConsentInfoUpdate(with: makeRequestParameters())
    }
    func loadAndPresentIfRequired(from presenter: UIViewController) async throws {
        try await ConsentForm.loadAndPresentIfRequired(from: presenter)
    }
    func presentPrivacyOptions(from presenter: UIViewController) async throws {
        try await ConsentForm.presentPrivacyOptionsForm(from: presenter)
    }
}

/// One controller belongs to the application. Its owned operation survives a caller's
/// cancellation so an on-screen SDK form retains the application-wide request gate.
@MainActor @Observable public final class AdMobConsentController {
    public private(set) var isBusy = false
    public private(set) var privacyOptionsRequired = false
    public private(set) var status = "Waiting for privacy update"
    public private(set) var revision = 0
    /// Called whenever this controller updates the client eligibility, including the busy gate.
    @ObservationIgnored public var eligibilityDidChange: (@MainActor () -> Void)?

    @ObservationIgnored private let client: AdClient
    @ObservationIgnored private let providerID: ProviderID
    @ObservationIgnored private let facade: any AdMobConsentFacade
    @ObservationIgnored private let presenterIsValid: @MainActor (UIViewController) -> Bool
    @ObservationIgnored private var operation: Task<Void, Never>?
    @ObservationIgnored private var operationIsOptions = false
    @ObservationIgnored private var launchSucceeded = false
    @ObservationIgnored private var activities: [ObjectIdentifier: ActivityRegistration] = [:]
    @ObservationIgnored private var idleWaiter: CheckedContinuation<Void, Never>?

    private struct ActivityRegistration {
        let sceneID: SceneID
        let activity: ActivityState
        let subscription: AdSubscription
        var retiring = false
    }

    public convenience init(client: AdClient, providerID: ProviderID,
                            configuration: AdMobConsentConfiguration = .init()) {
        self.init(client: client, providerID: providerID, facade: LiveAdMobConsentFacade(configuration: configuration))
    }

    init(client: AdClient, providerID: ProviderID, facade: any AdMobConsentFacade,
         presenterIsValid: (@MainActor (UIViewController) -> Bool)? = nil) {
        self.client = client
        self.providerID = providerID
        self.facade = facade
        self.presenterIsValid = presenterIsValid ?? Self.isValidPresenter
    }

    static func isValidPresenter(_ presenter: UIViewController) -> Bool {
        guard let window = presenter.viewIfLoaded?.window,
              let scene = window.windowScene, scene.activationState == .foregroundActive,
              !window.isHidden, let root = window.rootViewController else { return false }
        // A contained presenter can have no modal of its own while its ancestor
        // presents or transitions. Check the whole host hierarchy before UMP UI.
        var candidate: UIViewController? = presenter
        while let controller = candidate {
            guard isUnobstructed(controller) else { return false }
            candidate = controller.parent
        }
        // A presented controller's parent chain need not include the window root.
        return isUnobstructed(root)
    }

    private static func isUnobstructed(_ controller: UIViewController) -> Bool {
        controller.presentedViewController == nil && !controller.isBeingDismissed &&
        !controller.isBeingPresented && controller.transitionCoordinator == nil
    }

    public func registerScene(_ scene: SceneAds) {
        let key = ObjectIdentifier(scene.activity)
        guard activities[key] == nil else { return }
        let subscription = scene.activity.observe { [weak self] in self?.activityChanged() }
        activities[key] = ActivityRegistration(sceneID: scene.id, activity: scene.activity, subscription: subscription)
    }

    public func unregisterScene(id: SceneID) {
        for (key, existing) in activities where existing.sceneID == id {
            var registration = existing
            // Track physical activity objects independently: an old SDK presentation
            // and its replacement scene may share the same logical SceneID.
            if registration.activity.isInterrupted {
                registration.retiring = true
                activities[key] = registration
            } else {
                registration.subscription.cancel()
                activities.removeValue(forKey: key)
            }
        }
        activityChanged()
    }

    public func gather(from presenter: UIViewController?) async {
        guard let presenter else { return }
        if let operation { await operation.value; return }
        guard !launchSucceeded, presenterIsValid(presenter) else { return }
        let previousEligibility = client.eligibility(for: providerID)
        beginOperation(options: false)
        let task = Task { @MainActor [self, presenter] in
            defer { finishOperation() }
            await waitForIdleScenes()
            guard presenterIsValid(presenter) else {
                // No SDK update occurred, so no privacy preferences could have changed.
                setEligibility(previousEligibility)
                status = "Waiting for an active privacy presenter"
                return
            }
            guard let exclusion = client.beginPresentationExclusion() else {
                setEligibility(previousEligibility)
                status = "Waiting for advertising UI to finish"
                return
            }
            defer { exclusion.cancel() }
            do {
                try await facade.requestConsentInfoUpdate()
                guard presenterIsValid(presenter) else {
                    refreshEligibility()
                    status = "Waiting for an active privacy presenter"
                    return
                }
                try await facade.loadAndPresentIfRequired(from: presenter)
                refreshEligibility()
                launchSucceeded = true
            } catch {
                // A cached UMP decision remains the only authority after an update error.
                refreshEligibility(error: error)
            }
        }
        operation = task
        await task.value
    }

    public func showPrivacyOptions(from presenter: UIViewController?) async {
        guard let presenter else { return }
        if let operation {
            let wasOptions = operationIsOptions
            await operation.value
            if wasOptions { return }
        }
        guard privacyOptionsRequired, presenterIsValid(presenter), operation == nil else { return }
        let previousEligibility = client.eligibility(for: providerID)
        beginOperation(options: true)
        let task = Task { @MainActor [self, presenter] in
            defer { finishOperation() }
            await waitForIdleScenes()
            guard presenterIsValid(presenter) else {
                setEligibility(previousEligibility)
                status = "Waiting for an active privacy presenter"
                return
            }
            guard let exclusion = client.beginPresentationExclusion() else {
                setEligibility(previousEligibility)
                status = "Waiting for advertising UI to finish"
                return
            }
            defer { exclusion.cancel() }
            do {
                try await facade.presentPrivacyOptions(from: presenter)
                refreshEligibility()
            } catch { refreshEligibility(error: error) }
        }
        operation = task
        await task.value
    }

    private func beginOperation(options: Bool) {
        operationIsOptions = options
        isBusy = true
        setEligibility(.unknown)
    }

    private func finishOperation() {
        isBusy = false
        operation = nil
    }

    private func setEligibility(_ eligibility: AdEligibility) {
        client.setEligibility(eligibility, for: providerID)
        eligibilityDidChange?()
    }

    private func refreshEligibility(error: (any Error)? = nil) {
        revision += 1
        privacyOptionsRequired = facade.privacyOptionsRequired
        let allowed = facade.canRequestAds
        setEligibility(allowed ? .allowed(revision: revision) : .blocked("UMP cannot request ads"))
        status = allowed ? "Ads allowed by privacy settings" : "Ads blocked by privacy settings"
        if error != nil { status += " • Privacy update unavailable" }
    }

    private var hasInterruptedScene: Bool { activities.values.contains { $0.activity.isInterrupted } }

    private func waitForIdleScenes() async {
        guard hasInterruptedScene else { return }
        // Only the retained, serialized operation waits here; cancelling a view's
        // awaiting task never cancels this continuation or releases the gate.
        await withCheckedContinuation { idleWaiter = $0 }
    }

    private func activityChanged() {
        for (id, registration) in activities where registration.retiring && !registration.activity.isInterrupted {
            registration.subscription.cancel()
            activities.removeValue(forKey: id)
        }
        guard !hasInterruptedScene else { return }
        let waiter = idleWaiter
        idleWaiter = nil
        waiter?.resume()
    }
}
