import Foundation
import AdCore

public struct AdMobConfiguration: Sendable {
    /// Adaptive banner height. Large sizing preserves the SDK 13 default.
    public enum BannerSizing: Sendable { case anchoredAdaptive, largeAnchoredAdaptive }
    public enum AgeTreatment: Sendable, Equatable { case unspecified, child, teen }
    public enum Personalization: Sendable, Equatable { case unspecified, enabled, disabled }
    public enum ContentRating: String, Sendable { case general = "G", parentalGuidance = "PG", teen = "T", mature = "MA" }
    public struct RequestSettings: Sendable, Equatable {
        public var ageTreatment: AgeTreatment
        public var personalization: Personalization
        public var maximumContentRating: ContentRating?
        public var testDeviceIDs: [String]
        public var collectsCoarseLocation: Bool
        public init(ageTreatment: AgeTreatment = .unspecified, personalization: Personalization = .unspecified,
                    maximumContentRating: ContentRating? = nil, testDeviceIDs: [String] = [], collectsCoarseLocation: Bool = false) {
            self.ageTreatment = ageTreatment; self.personalization = personalization
            self.maximumContentRating = maximumContentRating; self.testDeviceIDs = testDeviceIDs
            self.collectsCoarseLocation = collectsCoarseLocation
        }
    }
    public let adUnitIDs: [PlacementID: String]
    public let requestSettings: RequestSettings
    public let bannerSizing: BannerSizing
    public init(adUnitIDs: [PlacementID: String], requestSettings: RequestSettings = RequestSettings(), bannerSizing: BannerSizing = .largeAnchoredAdaptive) throws {
        guard !adUnitIDs.isEmpty, adUnitIDs.allSatisfy({ !$0.key.rawValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !$0.value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }) else {
            throw AdFailure(kind: .invalidConfiguration, message: "AdMob requires nonempty placement and ad unit IDs")
        }
        self.adUnitIDs = adUnitIDs; self.requestSettings = requestSettings; self.bannerSizing = bannerSizing
    }
}
