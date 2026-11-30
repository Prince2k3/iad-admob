import XCTest

final class AdMobSmokeUITests: XCTestCase {
    @MainActor func testContentRemainsUsableWhenAdsAreDisabled() {
        let app = XCUIApplication(); app.launch()
        XCTAssertTrue(app.buttons["demo.next"].waitForExistence(timeout: 15))
        let remove = app.switches["demo.removeAds"]
        XCTAssertTrue(remove.exists)
        remove.tap()
        app.buttons["demo.next"].tap()
        XCTAssertTrue(app.staticTexts["demo.outcome"].exists)
        XCTAssertTrue(app.staticTexts["demo.eligibility"].exists)
    }
    @MainActor func testOfficialInterstitialReturnsToGame() throws {
        let app = XCUIApplication(); app.launch()
        let prepare = app.buttons["demo.prepare"]
        XCTAssertTrue(prepare.waitForExistence(timeout: 15))
        let eligibility = app.staticTexts["demo.eligibility"]
        let allowed = NSPredicate(format: "label CONTAINS %@", "Ads allowed")
        guard XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: allowed, object: eligibility)], timeout: 30) == .completed else {
            throw XCTSkip("Consent environment did not permit advertising requests")
        }
        prepare.tap()
        let outcome = app.staticTexts["demo.outcome"]
        let ready = NSPredicate(format: "label == %@", "Ad prepared")
        guard XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: ready, object: outcome)], timeout: 35) == .completed else {
            throw XCTSkip("Official test inventory unavailable in this network environment")
        }
        app.buttons["demo.next"].tap()
        let close = app.buttons["Close"]
        XCTAssertTrue(close.waitForExistence(timeout: 20))
        close.tap()
        let dismissed = NSPredicate(format: "label CONTAINS %@", "dismissed")
        expectation(for: dismissed, evaluatedWith: outcome)
        waitForExpectations(timeout: 10)
        XCTAssertTrue(app.buttons["demo.next"].isHittable)
    }

}
