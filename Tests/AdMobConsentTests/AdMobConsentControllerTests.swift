import Testing
import UIKit
import AdCore
import AdRuntime
import AdFakeProvider
@testable import AdMobConsent

@MainActor @Suite("AdMob consent orchestration", .serialized)
struct AdMobConsentControllerTests {
    @Test(arguments: [false, true])
    func consentExcludesOtherProvidersAcrossScenes(options: Bool) async throws {
        let google = FakeAdProvider(id: ProviderID("google"))
        let unity = FakeAdProvider(id: ProviderID("unity"))
        let placement = PlacementID("other.interstitial")
        let client = try AdClient(placements: [AdPlacement(id: placement, format: .interstitial,
            route: AdRoute(providerIDs: [unity.id]), policy: AdPolicy(cooldown: 0, maxPresentationsPerSession: .max))],
            providers: [google, unity])
        let facade = ControlledConsentFacade()
        facade.canRequestAds = true
        facade.privacyOptionsRequired = true
        let consent = AdMobConsentController(client: client, providerID: google.id,
            facade: facade, presenterIsValid: { _ in true })
        if options { await consent.gather(from: UIViewController()) }
        facade.suspendUpdate = !options
        facade.suspendOptions = options
        let scene = client.makeScene()
        consent.registerScene(scene)
        let windowScene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: windowScene)
        let presenter = UIViewController()
        window.rootViewController = presenter
        window.makeKeyAndVisible()
        defer { window.isHidden = true; window.rootViewController = nil }
        client.setEligibility(.allowed(revision: 1), for: unity.id)
        let caller = Task {
            if options { await consent.showPrivacyOptions(from: presenter) }
            else { await consent.gather(from: presenter) }
        }
        if options { await facade.waitForOptions() } else { await facade.updateStarted.wait() }
        #expect(scene.activity.isInterrupted)
        let anotherScene = client.makeScene()
        #expect(anotherScene.activity.isInterrupted)
        anotherScene.setActive(true)
        #expect(anotherScene.registerAnchor(presenter))
        #expect(await anotherScene.prepare(placement))
        // The other provider remains eligible for loading, while presentation is excluded.
        if anotherScene.activity.isInterrupted {
            #expect(await anotherScene.presentIfReady(placement, opportunity: OpportunityID()) == .skipped(.busy))
        }
        #expect(unity.presentationCount == 0)
        if options { facade.completeOptions() } else { facade.updateCompletion.open() }
        await caller.value
        #expect(!scene.activity.isInterrupted)
        #expect(!anotherScene.activity.isInterrupted)
        let released = try #require(client.beginPresentationExclusion())
        released.cancel()
    }

    @Test func ageTreatmentDefaultsAndRequestParameters() {
        let defaults = AdMobConsentConfiguration()
        #expect(!defaults.isTaggedForUnderAgeOfConsent)
        #expect(!LiveAdMobConsentFacade(configuration: defaults).makeRequestParameters().isTaggedForUnderAgeOfConsent)
        let underAge = AdMobConsentConfiguration(isTaggedForUnderAgeOfConsent: true)
        #expect(LiveAdMobConsentFacade(configuration: underAge).makeRequestParameters().isTaggedForUnderAgeOfConsent)
    }

    private func fixture(_ suppliedFacade: ControlledConsentFacade? = nil, valid: @escaping @MainActor (UIViewController) -> Bool = { _ in true }) throws -> (AdMobConsentController, AdClient, FakeAdProvider, ControlledConsentFacade) {
        let facade = suppliedFacade ?? ControlledConsentFacade()
        let provider = FakeAdProvider()
        let client = try AdClient(placements: [], providers: [provider])
        return (AdMobConsentController(client: client, providerID: provider.id, facade: facade, presenterIsValid: valid), client, provider, facade)
    }

    @Test func liveHostValidatorRejectsAncestorModalAndDismissal() async throws {
        let windowScene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: windowScene)
        let root = ConsentContainerHost()
        let child = UIViewController()
        root.addChild(child)
        root.view.addSubview(child.view)
        child.didMove(toParent: root)
        window.rootViewController = root
        window.makeKeyAndVisible()
        defer { window.isHidden = true; window.rootViewController = nil }
        #expect(AdMobConsentController.isValidPresenter(child))
        root.reportedModal = UIViewController()
        #expect(!AdMobConsentController.isValidPresenter(child))
        let provider = FakeAdProvider()
        let client = try AdClient(placements: [], providers: [provider])
        let facade = ControlledConsentFacade()
        let consent = AdMobConsentController(client: client, providerID: provider.id, facade: facade)
        await consent.gather(from: child)
        #expect(facade.calls.isEmpty)
        root.reportedModal = nil
        root.reportsDismissal = true
        #expect(!AdMobConsentController.isValidPresenter(child))
        root.reportsDismissal = false
        await consent.gather(from: child)
        #expect(facade.calls == ["update", "form"])
    }

    @Test func requestBeforeFormAndDeniedNeverInitializesSDK() async throws {
        let (consent, client, provider, facade) = try fixture()
        await consent.gather(from: UIViewController())
        #expect(facade.calls == ["update", "form"])
        #expect(client.eligibility(for: provider.id) == .blocked("UMP cannot request ads"))
        #expect(provider.initializeCount == 0)
        #expect(!consent.isBusy)
    }

    @Test func failedUpdateHonorsCachedDecisionAndCanRetry() async throws {
        let facade = ControlledConsentFacade()
        facade.canRequestAds = true
        facade.updateError = ConsentTestError.offline
        let (consent, client, provider, _) = try fixture(facade)
        await consent.gather(from: UIViewController())
        #expect(client.eligibility(for: provider.id) == .allowed(revision: 1))
        facade.updateError = nil
        await consent.gather(from: UIViewController())
        #expect(facade.calls == ["update", "update", "form"])
        #expect(consent.revision == 2)
    }

    @Test func invalidHostDoesNotPoisonLaterGatherOrClearKnownEligibility() async throws {
        let validity = ConsentHostValidity(false)
        let (consent, client, provider, facade) = try fixture(valid: { _ in validity.value })
        client.setEligibility(.allowed(revision: 7), for: provider.id)
        await consent.gather(from: nil)
        await consent.gather(from: UIViewController())
        #expect(facade.calls.isEmpty)
        #expect(client.eligibility(for: provider.id) == .allowed(revision: 7))
        validity.value = true
        await consent.gather(from: UIViewController())
        #expect(facade.calls == ["update", "form"])
    }

    @Test func twoWindowsCoalesceAndCallerCancellationKeepsFormGate() async throws {
        let facade = ControlledConsentFacade()
        facade.suspendForm = true
        facade.canRequestAds = true
        let (consent, client, provider, _) = try fixture(facade)
        let first = Task { await consent.gather(from: UIViewController()) }
        await facade.waitForForm()
        first.cancel()
        let second = Task { await consent.gather(from: UIViewController()) }
        #expect(consent.isBusy)
        #expect(client.eligibility(for: provider.id) == .unknown)
        facade.completeForm()
        await first.value
        await second.value
        #expect(facade.calls == ["update", "form"])
        #expect(!consent.isBusy)
        await consent.gather(from: UIViewController())
        #expect(facade.calls.count == 2)
    }

    @Test func optionsRequiredGuardAndRevisionRefresh() async throws {
        let (consent, client, provider, facade) = try fixture()
        await consent.showPrivacyOptions(from: UIViewController())
        #expect(facade.calls.isEmpty)
        facade.privacyOptionsRequired = true
        facade.canRequestAds = true
        await consent.gather(from: UIViewController())
        #expect(consent.privacyOptionsRequired)
        facade.canRequestAds = false
        await consent.showPrivacyOptions(from: UIViewController())
        #expect(facade.calls == ["update", "form", "options"])
        #expect(consent.revision == 2)
        #expect(client.eligibility(for: provider.id) == .blocked("UMP cannot request ads"))
    }

    @Test func optionsAcrossWindowsRemainSerializedAfterCallerCancellation() async throws {
        let facade = ControlledConsentFacade()
        facade.privacyOptionsRequired = true
        facade.canRequestAds = true
        let (consent, client, provider, _) = try fixture(facade)
        await consent.gather(from: UIViewController())
        facade.suspendOptions = true
        let first = Task { await consent.showPrivacyOptions(from: UIViewController()) }
        await facade.waitForOptions()
        first.cancel()
        let second = Task { await consent.showPrivacyOptions(from: UIViewController()) }
        for _ in 0..<100 { await Task.yield() }
        #expect(consent.isBusy)
        #expect(client.eligibility(for: provider.id) == .unknown)
        #expect(facade.calls.filter { $0 == "options" }.count == 1)
        facade.completeOptions()
        await first.value
        await second.value
        #expect(!consent.isBusy)
        #expect(consent.revision == 2)
    }

    @Test func interruptedSceneDelaysConsentAndBlocksNewRequests() async throws {
        let (consent, client, provider, facade) = try fixture()
        let scene = client.makeScene()
        consent.registerScene(scene)
        let interruption = scene.activity.beginInterruption()
        let gather = Task { await consent.gather(from: UIViewController()) }
        for _ in 0..<100 where !consent.isBusy { await Task.yield() }
        #expect(consent.isBusy)
        #expect(client.eligibility(for: provider.id) == .unknown)
        #expect(facade.calls.isEmpty)
        consent.unregisterScene(id: scene.id)
        #expect(facade.calls.isEmpty)
        scene.activity.endInterruption(interruption)
        await gather.value
        #expect(facade.calls == ["update", "form"])
    }

    @Test func visibleAdKeepsConsentBlockedAfterCallerCancellationAndSceneDisposal() async throws {
        let provider = FakeAdProvider()
        let facade = ControlledConsentFacade()
        facade.canRequestAds = true
        let placement = PlacementID("consent.interstitial")
        let client = try AdClient(placements: [AdPlacement(id: placement, format: .interstitial,
            route: AdRoute(providerIDs: [provider.id]), policy: AdPolicy(cooldown: 0, maxPresentationsPerSession: .max))], providers: [provider])
        let consent = AdMobConsentController(client: client, providerID: provider.id,
                                            facade: facade, presenterIsValid: { _ in true })
        var scene: SceneAds? = client.makeScene()
        let sceneID = try #require(scene).id
        consent.registerScene(try #require(scene))
        let windowScene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: windowScene)
        let presenter = UIViewController()
        window.rootViewController = presenter
        window.makeKeyAndVisible()
        defer { window.isHidden = true; window.rootViewController = nil }
        #expect(scene?.registerAnchor(presenter) == true)
        scene?.setActive(true)
        client.setEligibility(.allowed(revision: 1), for: provider.id)
        #expect(await scene?.prepare(placement) == true)
        let handle = try #require(provider.interstitials.first)
        let presented = ConsentGateSignal()
        let events = try #require(scene).observe { event in
            if event.kind == .presentationStarted { presented.open() }
        }
        defer { events.cancel() }
        weak let retainedScene = scene
        let adCaller = Task { [context = try #require(scene)] in
            await context.presentIfReady(placement, opportunity: OpportunityID())
        }
        await presented.wait()
        #expect(handle.isPresented)
        adCaller.cancel()
        #expect(await adCaller.value == .cancelled)
        scene?.dispose()
        consent.unregisterScene(id: sceneID)
        scene = nil
        #expect(retainedScene != nil)

        let consentBlocked = ConsentGateSignal()
        consent.eligibilityDidChange = { consentBlocked.open() }
        let consentCaller = Task { await consent.gather(from: presenter) }
        await consentBlocked.wait()
        #expect(consent.isBusy)
        #expect(client.eligibility(for: provider.id) == .unknown)
        #expect(facade.calls.isEmpty)
        let anotherScene = client.makeScene()
        anotherScene.setActive(true)
        #expect(await anotherScene.prepare(placement) == false)
        #expect(provider.interstitialLoadCount == 1)
        consentCaller.cancel()
        #expect(consent.isBusy)
        #expect(facade.calls.isEmpty)
        handle.dismiss()
        await consentCaller.value
        #expect(facade.calls == ["update", "form"])
        #expect(!consent.isBusy)
        #expect(handle.isDisposed)
        #expect(retainedScene == nil)
    }

    @Test func reusedSceneIDTracksRetiredAndReplacementActivityIndependently() async throws {
        let facade = ControlledConsentFacade()
        facade.suspendForm = true
        let (consent, client, provider, _) = try fixture(facade)
        let sceneID = SceneID()
        let oldScene = client.makeScene(id: sceneID)
        consent.registerScene(oldScene)
        let oldInterruption = oldScene.activity.beginInterruption()
        consent.unregisterScene(id: sceneID)
        // A separate client permits two real contexts with the same logical ID,
        // independent of the runtime registry's own scene-replacement behavior.
        let replacementClient = try AdClient(placements: [], providers: [provider])
        let replacement = replacementClient.makeScene(id: sceneID)
        consent.registerScene(replacement)
        let replacementInterruption = replacement.activity.beginInterruption()
        let blocked = ConsentGateSignal()
        consent.eligibilityDidChange = { blocked.open() }
        let caller = Task { await consent.gather(from: UIViewController()) }
        await blocked.wait()
        oldScene.activity.endInterruption(oldInterruption)
        for _ in 0..<30 { await Task.yield() }
        #expect(facade.calls.isEmpty)
        #expect(consent.isBusy)
        replacement.activity.endInterruption(replacementInterruption)
        await facade.waitForForm()
        facade.completeForm()
        await caller.value
        #expect(facade.calls == ["update", "form"])
        #expect(!consent.isBusy)
    }

    @Test func hostInvalidatedWhileWaitingCanRetry() async throws {
        let validity = ConsentHostValidity(true)
        let (consent, client, _, facade) = try fixture(valid: { _ in validity.value })
        let scene = client.makeScene()
        consent.registerScene(scene)
        let token = scene.activity.beginInterruption()
        let gather = Task { await consent.gather(from: UIViewController()) }
        for _ in 0..<100 where !consent.isBusy { await Task.yield() }
        validity.value = false
        scene.activity.endInterruption(token)
        await gather.value
        #expect(facade.calls.isEmpty)
        validity.value = true
        await consent.gather(from: UIViewController())
        #expect(facade.calls == ["update", "form"])
    }
}

private enum ConsentTestError: Error { case offline }

@MainActor private final class ControlledConsentFacade: AdMobConsentFacade {
    var canRequestAds = false
    var privacyOptionsRequired = false
    var updateError: (any Error)?
    var calls: [String] = []
    var suspendUpdate = false
    let updateStarted = ConsentGateSignal()
    let updateCompletion = ConsentGateSignal()
    var suspendForm = false
    var suspendOptions = false
    private var optionsCompletion: CheckedContinuation<Void, Never>?
    private var optionsEntered: CheckedContinuation<Void, Never>?
    private var didEnterOptions = false
    private var formCompletion: CheckedContinuation<Void, Never>?
    private var formEntered: CheckedContinuation<Void, Never>?
    private var entered = false
    func requestConsentInfoUpdate() async throws {
        calls.append("update")
        if suspendUpdate { updateStarted.open(); await updateCompletion.wait() }
        if let updateError { throw updateError }
    }
    func loadAndPresentIfRequired(from: UIViewController) async throws {
        calls.append("form")
        entered = true
        formEntered?.resume(); formEntered = nil
        if suspendForm { await withCheckedContinuation { formCompletion = $0 } }
    }
    func presentPrivacyOptions(from: UIViewController) async throws {
        calls.append("options")
        didEnterOptions = true
        optionsEntered?.resume(); optionsEntered = nil
        if suspendOptions { await withCheckedContinuation { optionsCompletion = $0 } }
    }
    func waitForOptions() async {
        if didEnterOptions { return }
        await withCheckedContinuation { optionsEntered = $0 }
    }
    func completeOptions() { optionsCompletion?.resume(); optionsCompletion = nil }
    func waitForForm() async {
        if entered { return }
        await withCheckedContinuation { formEntered = $0 }
    }
    func completeForm() { formCompletion?.resume(); formCompletion = nil }
}

@MainActor private final class ConsentHostValidity {
    var value: Bool
    init(_ value: Bool) { self.value = value }
}

@MainActor private final class ConsentGateSignal {
    private var isOpen = false
    private var waiter: CheckedContinuation<Void, Never>?
    func open() {
        isOpen = true
        waiter?.resume()
        waiter = nil
    }
    func wait() async {
        if isOpen { return }
        await withCheckedContinuation { waiter = $0 }
    }
}

@MainActor private final class ConsentContainerHost: UIViewController {
    var reportedModal: UIViewController?
    var reportsDismissal = false
    override var presentedViewController: UIViewController? { reportedModal }
    override var isBeingDismissed: Bool { reportsDismissal }
}
