import UIKit
import Observation
import UserMessagingPlatform
import AdCore
import AdRuntime

/// Sample consent orchestration. ATT authorization is a separate host decision.
@MainActor @Observable final class AdMobConsentController {
    private let client: AdClient
    private let providerID: ProviderID
    private var launchTask: Task<Void, Never>?
    private var revision = 0
    private var optionsPresented = false
    private(set) var status = "Waiting for privacy update"
    private(set) var privacyOptionsRequired = false
    init(client: AdClient, providerID: ProviderID) { self.client = client; self.providerID = providerID }

    func gather(from presenter: UIViewController) async {
        if let launchTask { await launchTask.value; return }
        let task = Task { @MainActor [self, weak presenter] in
            guard let presenter else { return }
            do {
                try await ConsentInformation.shared.requestConsentInfoUpdate(with: RequestParameters())
                try await ConsentForm.loadAndPresentIfRequired(from: presenter)
                refreshEligibility()
            } catch {
                // UMP may permit requests using a previous valid decision even when an update fails.
                refreshEligibility(error: error.localizedDescription)
            }
        }
        launchTask = task
        await task.value
    }
    func showPrivacyOptions(from presenter: UIViewController) async {
        guard privacyOptionsRequired, !optionsPresented else { return }
        optionsPresented = true
        defer { optionsPresented = false }
        client.setEligibility(.unknown, for: providerID)
        do { try await ConsentForm.presentPrivacyOptionsForm(from: presenter); refreshEligibility() }
        catch { refreshEligibility(error: error.localizedDescription) }
    }
    private func refreshEligibility(error: String? = nil) {
        revision += 1
        privacyOptionsRequired = ConsentInformation.shared.privacyOptionsRequirementStatus == .required
        let allowed = ConsentInformation.shared.canRequestAds
        client.setEligibility(allowed ? .allowed(revision: revision) : .blocked("UMP cannot request ads"), for: providerID)
        status = allowed ? "Ads allowed by privacy settings" : "Ads blocked by privacy settings"
        if error != nil { status += " • Privacy update unavailable" }
    }
}
