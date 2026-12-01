import AdCore

/// Google configuration is process-wide, even when a client registers multiple provider IDs.
@MainActor final class GoogleAdsInitializationCoordinator {
    static let shared = GoogleAdsInitializationCoordinator()
    private var settings: AdMobConfiguration.RequestSettings?
    private var task: Task<Void, Never>?

    func initialize(settings: AdMobConfiguration.RequestSettings,
                    facade: any GoogleAdsFacade, providerID: ProviderID) async throws {
        if let current = self.settings, current != settings {
            throw AdFailure(kind: .invalidConfiguration,
                            message: "Conflicting process-wide Google advertising settings", providerID: providerID)
        }
        if let task { await task.value; return }
        self.settings = settings
        // The SDK startup belongs to the process, not the first caller's cancellation scope.
        let startup = Task { @MainActor in
            facade.configure(settings)
            await facade.start()
        }
        task = startup
        await startup.value
    }
}
