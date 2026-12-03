import XCTest

@MainActor
final class ConnectIntervalsProof: XCTestCase {
	func testConnectIntervals() {
		OnboardingConnectionProofScreen.resultMatrix(self)
	}

	func testSignInLaterFromSettings() {
		OnboardingConnectionProofScreen.signInLater(self)
	}
}

@MainActor
final class IntervalsSignInProof: XCTestCase {
	func testDisclosureShowsBeforeAnySignIn() throws {
		let app = XCUIApplication()
		TutorialHarness.launch(app)
		TutorialHarness.waitForLabel(app, TutorialHarness.notice)
		TutorialHarness.named(app, "notice.continue").tap()
		OnboardingConnectionProofScreen.assertDisclosure(app, prefix: "connect")
		TutorialHarness.attach(self, name: "sign-in-disclosure-onboarding-light", app: app)
		let skip = TutorialHarness.named(app, "connect.skip")
		TutorialHarness.scroll(app, to: skip)
		skip.tap()
		let start = TutorialHarness.named(app, "starter.start")
		TutorialHarness.wait(start, until: .hittable)
		start.tap()
		TutorialHarness.agreeToProviderConsent(app)
		TutorialHarness.openCredentials(app)
		OnboardingConnectionProofScreen.assertDisclosure(app, prefix: "training")
		TutorialHarness.attach(self, name: "sign-in-disclosure-settings-light", app: app)
		XCTAssertEqual(try TutorialHarness.trainingReceipt(app).signIns, 0)
	}

	func testSignInCompletesThroughTheStubbedSession() throws {
		let app = XCUIApplication()
		TutorialHarness.launch(app)
		TutorialHarness.completeOnboarding(app) {
			TutorialHarness.wait(TutorialHarness.named(app, "connect.continue"), until: .hittable)
			XCTAssertFalse(TutorialHarness.named(app, "connect.signIn").exists)
			TutorialHarness.attach(self, name: "sign-in-onboarding-connected-light", app: app)
		}
		let receipt = try TutorialHarness.trainingReceipt(app)
		XCTAssertEqual(receipt.signIns, 1)
		XCTAssertEqual(receipt.key, "athleteA")
	}
}
