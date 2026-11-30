import AdCore

enum AdMobErrorMapper {
    static func map(_ error: any Error, providerID: ProviderID) -> AdFailure {
        if let failure = error as? AdFailure { return failure }
        guard let error = error as? GoogleAdsError else {
            return AdFailure(kind: error is CancellationError ? .cancelled : .provider, message: "AdMob request failed", providerID: providerID)
        }
        let kind: AdFailure.Kind = switch error.kind {
        case .noFill: .noFill
        case .network: .network
        case .invalidRequest: .invalidConfiguration
        case .presentation: .presentation
        case .other: .provider
        }
        return AdFailure(kind: kind, message: "AdMob \(kind.rawValue)", providerID: providerID, code: String(error.code))
    }
}
