import UIKit
import Testing
import AdCore
import AdRuntime
import AdTesting
@testable import AdMobAdapter

@Suite(.serialized) @MainActor
struct ProviderContractTests {
    @Test(arguments: [false, true])
    func actualGoogleHandleSatisfiesSharedRewardContract(earned: Bool) async throws {
        let physical = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: physical)
        let presenter = UIViewController()
        window.rootViewController = presenter; window.makeKeyAndVisible()
        defer { window.isHidden = true; window.rootViewController = nil }
        let spy = RewardedSpy()
        let clock = ManualAdClock()
        let handle = AdMobRewarded(ad: spy, providerID: ProviderID("admob"), expiresAt: 1800, clock: clock)
        defer { handle.dispose() }
        let scenario = ProviderRewardedScenario(handle: handle,
            earn: { spy.event?(.earned(AdReward(amount: 1, type: "coin"))) },
            dismiss: { spy.event?(.dismissed) })
        let result = await scenario.run(from: presenter, steps: earned ? [.earn, .earn, .dismiss] : [.dismiss])
        #expect(result.earnedRewards.count == (earned ? 1 : 0))
        #expect(result.dismissalCount == 1)
        #expect(spy.presentationCount == 1)
    }
}
