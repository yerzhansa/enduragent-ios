import EnduragentCoach
import EnduragentCoachFixtures
import XCTest

@MainActor
final class TrainingStorageProof: XCTestCase {
	func testUnavailableStorageRecovers() {
		TrainingStorageProofScreen.unavailable(self)
	}

	func testMalformedStorageCanBeCorrected() {
		TrainingStorageProofScreen.malformed(self)
	}
}

@MainActor
enum TrainingStorageProofScreen {
	static let locked = "Unlock your iPhone to read your intervals.icu connection. Then try again."
	static let unavailable =
		"Your intervals.icu connection is temporarily unavailable because secure storage couldn't be read. Try again."
	static let secrets = [
		"fixture-malformed-secret", "fixture-credits-key", FixtureTrainingPeer.Key.athleteA.secret,
	]

	static func unavailable(_ test: XCTestCase) {
		let app = connectedConversation()
		TutorialHarness.relaunchKeepingStore(app, keychain: .unavailable)
		TutorialHarness.waitForIdentifier(
			app, "chat.composer.notice",
			reading:
				"Secure storage is temporarily unavailable. Your conversation, History and memory are still here. Try again."
		)
		assertConversation(app)
		openTraining(app)
		TutorialHarness.waitForIdentifier(app, "training.notice", reading: unavailable)
		XCTAssertFalse(TutorialHarness.named(app, "training.signIn").exists)
		XCTAssertEqual(TutorialHarness.named(app, "training.displayAction").label, "Try again")
		capture(test, app, name: "training-storage-unavailable")
		TutorialHarness.returnToChat(app)
		TutorialHarness.fixtureControl(app, "fixture.restoreSecureStorage")
		openTraining(app)
		TutorialHarness.named(app, "training.displayAction").tap()
		TutorialHarness.waitForIdentifier(app, "training.athlete", reading: "Ada Kovač")
		TutorialHarness.waitForIdentifier(app, "training.fitness", reading: "Fitness 42")
		TutorialHarness.wait(TutorialHarness.named(app, "training.notice"), until: .absent)
		capture(test, app, name: "training-storage-recovered")
		TutorialHarness.returnToChat(app)
		assertConversation(app)
		TutorialHarness.wait(TutorialHarness.named(app, "chat.composer.notice"), until: .absent)
		assertRecordsContainNoSecrets(app)
	}

	static func malformed(_ test: XCTestCase) {
		let app = connectedConversation()
		TutorialHarness.relaunchKeepingStore(app, keychain: .malformedIntervals)
		assertConversation(app)
		let malformed = say(Catalog.connectErrorStorageMalformed)
		openTraining(app)
		TutorialHarness.waitForIdentifier(app, "training.notice", reading: malformed)
		let signIn = TutorialHarness.named(app, "training.signIn")
		XCTAssertEqual(signIn.label, say(Catalog.connectSignIn))
		capture(test, app, name: "training-storage-malformed")
		TutorialHarness.returnToChat(app)
		TutorialHarness.fixtureControl(app, "fixture.failCredentialWrite")
		openTraining(app)
		TutorialHarness.scroll(app, to: signIn)
		signIn.tap()
		TutorialHarness.waitForIdentifier(
			app, "training.saved", reading: say(Catalog.connectErrorConnectionNotSaved))
		TutorialHarness.waitForIdentifier(app, "training.notice", reading: malformed)
		capture(test, app, name: "training-correction-not-saved")
		TutorialHarness.scroll(app, to: signIn)
		signIn.tap()
		TutorialHarness.waitForIdentifier(
			app, "training.saved", reading: say(Catalog.planViewEndedSaved))
		TutorialHarness.waitForIdentifier(app, "training.athlete", reading: "Ada Kovač")
		TutorialHarness.waitForIdentifier(app, "training.form", reading: "Form -7")
		XCTAssertFalse(signIn.exists)
		capture(test, app, name: "training-correction-saved")
		TutorialHarness.returnToChat(app)
		assertConversation(app)
		TutorialHarness.exchange(app, "fixture:training-data")
		TutorialHarness.waitForLabel(app, "I can read Ada Kovač's training profile and calendar.")
		assertNoSecrets(app)
		assertRecordsContainNoSecrets(app)
	}

	static func openTraining(_ app: XCUIApplication) {
		TutorialHarness.openSettings(app)
		TutorialHarness.named(app, "settings.training").tap()
		TutorialHarness.wait(TutorialHarness.named(app, "training.notice"))
	}

	static func assertNoSecrets(_ app: XCUIApplication) {
		let labels = app.staticTexts.allElementsBoundByIndex.map(\.label).joined(separator: "\n")
		for secret in secrets { XCTAssertFalse(labels.contains(secret)) }
	}

	private static func connectedConversation() -> XCUIApplication {
		let app = XCUIApplication()
		TutorialHarness.launch(app)
		TutorialHarness.completeOnboarding(app)
		TutorialHarness.exchange(app, TutorialHarness.remember)
		TutorialHarness.waitForLabel(app, TutorialHarness.rememberReply)
		return app
	}

	private static func assertConversation(_ app: XCUIApplication) {
		TutorialHarness.waitForLabel(app, TutorialHarness.remember)
		TutorialHarness.waitForLabel(app, TutorialHarness.rememberReply)
		XCTAssertFalse(TutorialHarness.named(app, "notice.continue").exists)
		assertNoSecrets(app)
	}

	private static func say(_ key: CatalogKey) -> String {
		CatalogPhrasebook(tag: .en).say(key)
	}

	private static func assertRecordsContainNoSecrets(_ app: XCUIApplication) {
		TutorialHarness.openRecords(app)
		let rows = TutorialHarness.recordRowLabels(app)
		XCTAssertFalse(rows.isEmpty)
		for secret in secrets { XCTAssertFalse(rows.contains { $0.contains(secret) }) }
		TutorialHarness.returnToChat(app)
	}

	private static func capture(_ test: XCTestCase, _ app: XCUIApplication, name: String) {
		assertNoSecrets(app)
		let luminance = TutorialHarness.meanLuminance(app.screenshot())
		XCTAssertGreaterThan(luminance, 0.4)
		TutorialHarness.attach(test, name: "\(name)-light", app: app)
	}
}
