import EnduragentCoach
import XCTest

@MainActor
enum TrainingSettingsProofScreen {
	static let missing = "intervals.icu is not connected. Connect to add workouts to your calendar."
	static let english = CatalogPhrasebook(tag: .en)

	static func connectLater(_ test: XCTestCase) {
		let app = launch(connected: false)
		TutorialHarness.exchange(app, TutorialHarness.weekQuestion)
		XCTAssertEqual(TutorialHarness.lastClaimAccount(app), "unconnected")
		TutorialHarness.returnToChat(app)
		TutorialHarness.openCredentials(app)
		capture(test, app, name: "connect-later-before")
		signIn(app)
		assertAda(app)
		capture(test, app, name: "connect-later-saved")
		let account = TutorialHarness.connectedAccount(app)
		TutorialHarness.relaunchKeepingStore(app)
		TutorialHarness.waitForLabel(app, TutorialHarness.weekQuestion)
		TutorialHarness.openCredentials(app)
		XCTAssertEqual(TutorialHarness.connectedAccount(app), account)
		TutorialHarness.returnToChat(app)
		TutorialHarness.exchange(app, TutorialHarness.remember)
		TutorialHarness.waitForLabel(app, TutorialHarness.rememberReply)
		XCTAssertEqual(TutorialHarness.lastClaimAccount(app), account)
		TutorialHarness.returnToChat(app)
		TutorialHarness.openHistory(app)
		TutorialHarness.waitForLabel(app, "No past conversations yet.")
		capture(test, app, name: "connect-later-history")
		TutorialHarness.returnToChat(app)
	}

	static func deniedSignIn(_ test: XCTestCase) throws {
		let app = launchWithOldKey(store: .fresh, signIn: .denied)
		TutorialHarness.openCredentials(app)
		assertSignInRequired(app)
		signIn(app, saved: false)
		TutorialHarness.waitForIdentifier(
			app, "training.saved", reading: english.say(Catalog.connectErrorSignInDenied))
		assertSignInRequired(app)
		XCTAssertFalse(TutorialHarness.named(app, "training.athlete").exists)
		capture(test, app, name: "sign-in-denied")
		let receipt = try TutorialHarness.trainingReceipt(app)
		XCTAssertEqual(receipt.signIns, 1)
		XCTAssertEqual(receipt.revoked, [])
	}

	static func legacyKey(_ test: XCTestCase) throws {
		let app = launchWithOldKey(store: .completedBeforeUpgrade, signIn: .athleteA)
		let note = TutorialHarness.named(app, "chat.note")
		TutorialHarness.wait(note)
		let conversation = note.label
		XCTAssertTrue(conversation.contains("Endurance with tempo"), conversation)
		TutorialHarness.openCredentials(app)
		assertSignInRequired(app)
		XCTAssertFalse(TutorialHarness.named(app, "training.athlete").exists)
		capture(test, app, name: "legacy-key-sign-in-required")
		signIn(app)
		assertAda(app)
		TutorialHarness.wait(TutorialHarness.named(app, "training.notice"), until: .absent)
		TutorialHarness.wait(TutorialHarness.named(app, "training.signIn"), until: .absent)
		capture(test, app, name: "legacy-key-signed-in")
		TutorialHarness.returnToChat(app)
		TutorialHarness.waitForIdentifier(app, "chat.note", reading: conversation)
		TutorialHarness.exchange(app, "fixture:training-data")
		TutorialHarness.waitForLabel(app, "I can read Ada Kovač's training profile and calendar.")
		capture(test, app, name: "legacy-key-conversation-kept")
		XCTAssertEqual(try TutorialHarness.trainingReceipt(app).signIns, 1)
	}

	static func sameAthlete(_ test: XCTestCase) {
		let app = launchWithOldKey(store: .unknownWriteBeforeUpgrade, signIn: .athleteA)
		TutorialHarness.waitForLabel(app, "Workout review")
		ReviewCardScreen.assertButtons(app, .checkAgainOrCancel)
		capture(test, app, name: "same-athlete-review-before")
		TutorialHarness.openCredentials(app)
		assertSignInRequired(app)
		signIn(app)
		XCTAssertFalse(app.alerts.firstMatch.exists)
		assertAda(app)
		capture(test, app, name: "same-athlete-saved")
		TutorialHarness.returnToChat(app)
		checkAgain(app)
		ReviewCardScreen.assertButtons(app, .approveOrCancel)
		TutorialHarness.named(app, "chat.preview.add").tap()
		TutorialHarness.waitForLabel(app, TutorialHarness.done)
		capture(test, app, name: "same-athlete-added")
	}

	static func differentAthlete(_ test: XCTestCase) throws {
		let app = launchWithOldKey(store: .unknownWriteBeforeUpgrade, signIn: .athleteB)
		TutorialHarness.waitForLabel(app, "Workout review")
		TutorialHarness.openCredentials(app)
		assertSignInRequired(app)
		signIn(app, saved: false)
		let alert = app.alerts.firstMatch
		TutorialHarness.wait(alert)
		XCTAssertTrue(
			alert.staticTexts[english.say(Catalog.settingsTrainingSwitchTitle)].exists)
		let detail = english.say(
			Catalog.settingsTrainingSwitchDetail, ["current": "i1001", "new": "i2002"])
		XCTAssertTrue(
			alert.staticTexts.matching(NSPredicate(format: "label == %@", detail)).firstMatch
				.exists, detail)
		capture(test, app, name: "different-athlete-confirmation")
		alert.buttons[english.say(Catalog.commonCancel)].tap()
		TutorialHarness.wait(alert, until: .absent)
		assertSignInRequired(app)
		XCTAssertFalse(TutorialHarness.named(app, "training.athlete").exists)
		let canceled = try TutorialHarness.trainingReceipt(app)
		XCTAssertEqual(canceled.revoked, ["athleteB"])
		TutorialHarness.openCredentials(app)
		signIn(app, saved: false)
		TutorialHarness.wait(alert)
		alert.buttons[english.say(Catalog.settingsTrainingSwitch)].tap()
		TutorialHarness.waitForIdentifier(app, "training.athlete", reading: "Bo Lind")
		TutorialHarness.waitForIdentifier(
			app, "training.saved", reading: english.say(Catalog.planViewEndedSaved))
		capture(test, app, name: "different-athlete-saved")
		XCTAssertEqual(try TutorialHarness.trainingReceipt(app).key, "athleteB")
		checkAgain(app)
		TutorialHarness.wait(TutorialHarness.named(app, "chat.preview.cancel"), until: .enabled)
		ReviewCardScreen.assertButtons(app, .checkAgainOrCancel)
		TutorialHarness.waitForIdentifier(
			app, "chat.review.notice",
			reading: english.say(Catalog.workoutsUnconfirmed, ["service": "intervals.icu"]))
		capture(test, app, name: "different-athlete-old-review")
		let checked = try TutorialHarness.trainingReceipt(app)
		XCTAssertEqual(checked.athleteBCalendarCalls, 0)
		XCTAssertEqual(checked.athleteBWrites, 0)
	}

	static func disconnect(_ test: XCTestCase) throws {
		let app = launch()
		TutorialHarness.exchange(app, TutorialHarness.weekQuestion)
		TutorialHarness.startNewConversation(app)
		TutorialHarness.exchange(app, TutorialHarness.remember)
		TutorialHarness.openCredentials(app)
		TutorialHarness.named(app, "training.disconnect").tap()
		let alert = app.alerts.firstMatch
		TutorialHarness.wait(alert)
		capture(test, app, name: "disconnect-confirmation")
		alert.buttons["Cancel"].tap()
		TutorialHarness.wait(alert, until: .absent)
		assertAda(app)
		confirmDisconnect(app)
		TutorialHarness.waitForIdentifier(
			app, "training.saved",
			reading: english.say(Catalog.settingsTrainingDisconnectedRevoked))
		TutorialHarness.waitForIdentifier(app, "training.notice", reading: missing)
		TutorialHarness.wait(TutorialHarness.named(app, "training.signIn"))
		XCTAssertFalse(TutorialHarness.named(app, "training.athlete").exists)
		XCTAssertFalse(TutorialHarness.named(app, "training.disconnect").exists)
		capture(test, app, name: "disconnected-connect-offered")
		let receipt = try TutorialHarness.trainingReceipt(app)
		XCTAssertEqual(receipt.key, "deleted")
		XCTAssertEqual(receipt.revoked, ["athleteA"])
		TutorialHarness.waitForLabel(app, TutorialHarness.rememberReply)
		TutorialHarness.openHistory(app)
		let row = TutorialHarness.historyRows(app).firstMatch
		TutorialHarness.wait(row, until: .hittable)
		row.tap()
		TutorialHarness.waitForLabel(app, TutorialHarness.weekQuestion)
		capture(test, app, name: "disconnected-history")
		TutorialHarness.returnToChat(app)
		TutorialHarness.exchange(app, TutorialHarness.weekQuestion)
		XCTAssertEqual(TutorialHarness.lastClaimAccount(app), "unconnected")
		capture(test, app, name: "disconnected-next-turn")
		TutorialHarness.returnToChat(app)
	}

	static func disconnectOffline(_ test: XCTestCase) throws {
		let app = XCUIApplication()
		TutorialHarness.launch(app, arguments: FixtureArguments(revocation: .offline))
		TutorialHarness.completeOnboarding(app)
		TutorialHarness.openCredentials(app)
		confirmDisconnect(app)
		TutorialHarness.waitForIdentifier(
			app, "training.saved",
			reading: english.say(Catalog.settingsTrainingDisconnectedNotRevoked))
		TutorialHarness.wait(TutorialHarness.named(app, "training.signIn"))
		XCTAssertFalse(TutorialHarness.named(app, "training.athlete").exists)
		capture(test, app, name: "disconnected-not-revoked")
		let receipt = try TutorialHarness.trainingReceipt(app)
		XCTAssertEqual(receipt.key, "deleted")
		XCTAssertEqual(receipt.revoked, [])
	}

	private static func launch(connected: Bool = true) -> XCUIApplication {
		let app = XCUIApplication()
		TutorialHarness.launch(app)
		if connected {
			TutorialHarness.completeOnboarding(app)
		} else {
			TutorialHarness.startUnconnected(app)
		}
		return app
	}

	private static func launchWithOldKey(
		store: FixtureStorePolicy, signIn: FixtureSignInOutcome
	) -> XCUIApplication {
		let app = XCUIApplication()
		TutorialHarness.launch(
			app,
			arguments: FixtureArguments(
				store: store, keychain: .oldIntervalsKey, onboarded: true, signIn: signIn))
		TutorialHarness.agreeToProviderConsent(app)
		return app
	}

	static func signIn(_ app: XCUIApplication, saved: Bool = true) {
		let signIn = TutorialHarness.named(app, "training.signIn")
		TutorialHarness.scroll(app, to: signIn)
		signIn.tap()
		if saved {
			TutorialHarness.waitForIdentifier(
				app, "training.saved", reading: english.say(Catalog.planViewEndedSaved))
		}
	}

	private static func checkAgain(_ app: XCUIApplication) {
		let checkAgain = TutorialHarness.named(app, "chat.preview.checkAgain")
		TutorialHarness.wait(checkAgain, until: .hittable)
		checkAgain.tap()
	}

	private static func confirmDisconnect(_ app: XCUIApplication) {
		let disconnect = TutorialHarness.named(app, "training.disconnect")
		TutorialHarness.scroll(app, to: disconnect)
		disconnect.tap()
		let alert = app.alerts.firstMatch
		TutorialHarness.wait(alert)
		alert.buttons[english.say(Catalog.settingsTrainingDisconnect)].tap()
		TutorialHarness.wait(alert, until: .absent)
	}

	static func assertSignInRequired(_ app: XCUIApplication) {
		TutorialHarness.waitForIdentifier(
			app, "training.notice", reading: english.say(Catalog.connectErrorSignInRequired))
		TutorialHarness.wait(TutorialHarness.named(app, "training.signIn"))
	}

	private static func assertAda(_ app: XCUIApplication) {
		TutorialHarness.waitForIdentifier(app, "training.athlete", reading: "Ada Kovač")
		TutorialHarness.waitForIdentifier(app, "training.fitness", reading: "Fitness 42")
		TutorialHarness.waitForIdentifier(app, "training.fatigue", reading: "Fatigue 49")
		TutorialHarness.waitForIdentifier(app, "training.form", reading: "Form -7")
	}

	private static func capture(_ test: XCTestCase, _ app: XCUIApplication, name: String) {
		let luminance = TutorialHarness.meanLuminance(app.screenshot())
		XCTAssertGreaterThan(luminance, 0.4)
		TutorialHarness.attach(test, name: "\(name)-light", app: app)
	}
}
