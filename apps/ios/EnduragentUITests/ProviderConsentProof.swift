import XCTest

final class ProviderConsentProof: XCTestCase {
	func testDecliningKeepsChatClosedAndRelaunchAsksAgain() {
		let app = XCUIApplication()
		TutorialHarness.launch(app)
		TutorialHarness.wait(TutorialHarness.named(app, "connect.skip"))
		TutorialHarness.named(app, "connect.skip").tap()
		TutorialHarness.wait(TutorialHarness.named(app, "starter.start"))
		TutorialHarness.named(app, "starter.start").tap()
		let decline = TutorialHarness.named(app, "consent.decline")
		TutorialHarness.wait(decline)
		let acceptLabel = TutorialHarness.named(app, "consent.accept").label
		XCTAssertFalse(TutorialHarness.named(app, "chat.composer").exists)
		TutorialHarness.attach(self, name: "provider-consent", app: app)
		decline.tap()
		TutorialHarness.wait(TutorialHarness.named(app, "consent.resume"))
		XCTAssertEqual(TutorialHarness.named(app, "consent.resume").label, acceptLabel)
		XCTAssertFalse(TutorialHarness.named(app, "chat.composer").exists)
		XCTAssertFalse(TutorialHarness.named(app, "starter.start").exists)
		TutorialHarness.relaunchKeepingStore(app)
		TutorialHarness.wait(decline)
		decline.tap()
		TutorialHarness.wait(TutorialHarness.named(app, "consent.resume"))
		XCTAssertFalse(TutorialHarness.named(app, "starter.progress").exists)
		XCTAssertFalse(TutorialHarness.named(app, "starter.start").exists)
		XCTAssertFalse(TutorialHarness.named(app, "chat.composer").exists)
		TutorialHarness.attach(self, name: "provider-consent-deferred", app: app)
		TutorialHarness.named(app, "consent.resume").tap()
		TutorialHarness.wait(TutorialHarness.named(app, "chat.composer"))
		XCTAssertFalse(TutorialHarness.named(app, "consent.accept").exists)
		XCTAssertFalse(TutorialHarness.named(app, "consent.resume").exists)
		TutorialHarness.attach(self, name: "provider-consent-deferred-accepted", app: app)
		TutorialHarness.exchange(app, TutorialHarness.weekQuestion)
		TutorialHarness.waitForLabel(app, TutorialHarness.weekReply)
		TutorialHarness.openRecords(app)
		TutorialHarness.waitForRecordCount(app, "providerConsent", "providerConsent 1")
		TutorialHarness.returnToChat(app)
	}

	func testConsentCardIsReadableTappableAndPassesTheContrastAudit() throws {
		let app = XCUIApplication()
		TutorialHarness.launch(app)
		TutorialHarness.wait(TutorialHarness.named(app, "connect.skip"))
		TutorialHarness.named(app, "connect.skip").tap()
		TutorialHarness.wait(TutorialHarness.named(app, "starter.start"))
		TutorialHarness.named(app, "starter.start").tap()
		TutorialHarness.wait(TutorialHarness.named(app, "consent.accept"))
		let title = app.staticTexts["Your coach uses AI"]
		XCTAssertTrue(title.isHittable, "the card title is not on screen")
		XCTAssertEqual(
			TutorialHarness.named(app, "consent.health").label,
			"Training suggestions, not medical advice.")
		for identifier in [
			"consent.body", "consent.health", "consent.privacy", "consent.accept",
			"consent.decline",
		] {
			XCTAssertTrue(
				TutorialHarness.named(app, identifier).isHittable, "\(identifier) is not on screen")
		}
		try app.performAccessibilityAudit(for: [.contrast, .textClipped, .hitRegion])
		TutorialHarness.attach(self, name: "provider-consent-card-audited", app: app)
		TutorialHarness.named(app, "consent.privacy").tap()
		let safari = XCUIApplication(bundleIdentifier: "com.apple.mobilesafari")
		TutorialHarness.wait(safari, until: .foreground)
		app.activate()
		TutorialHarness.wait(app, until: .foreground)
		let accept = TutorialHarness.named(app, "consent.accept")
		TutorialHarness.wait(accept, until: .hittable)
		accept.tap()
		TutorialHarness.wait(TutorialHarness.named(app, "chat.composer"))
	}
}
