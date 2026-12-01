/// Application-supplied age treatment for Google's consent request.
public struct AdMobConsentConfiguration: Sendable {
    /// The application is responsible for determining the correct age treatment.
    public var isTaggedForUnderAgeOfConsent: Bool

    public init(isTaggedForUnderAgeOfConsent: Bool = false) {
        self.isTaggedForUnderAgeOfConsent = isTaggedForUnderAgeOfConsent
    }
}
