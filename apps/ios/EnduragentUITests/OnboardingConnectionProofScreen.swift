import EnduragentCoach
import XCTest

@MainActor
enum OnboardingConnectionProofScreen {
	static func resultMatrix(_ test: XCTestCase) {
		let app = XCUIApplication()
		TutorialHarness.launch(app)
		enterConnect(app)
		signIn(app)
		assertAda(app)
		capture(test, app, name: "onboarding-saved")
		finishOnboarding(app)

		TutorialHarness.launch(app, arguments: FixtureArguments(credentialWriteFault: .failOnce))
		enterConnect(app)
		TutorialHarness.named(app, "connect.signIn").tap()
		TutorialHarness.waitForIdentifier(
			app, "connect.saved", reading: "The connection wasn't saved. Try again.")
		XCTAssertFalse(TutorialHarness.named(app, "connect.continue").exists)
		XCTAssertTrue(TutorialHarness.named(app, "connect.skip").exists)
		capture(test, app, name: "onboarding-not-saved")
		TutorialHarness.named(app, "connect.signIn").tap()
		TutorialHarness.waitForIdentifier(app, "connect.saved", reading: "Saved")
		assertAda(app)
		capture(test, app, name: "onboarding-save-recovered")
		finishOnboarding(app)

		for display in FixtureTrainingDisplay.allCases {
			TutorialHarness.launch(app, arguments: FixtureArguments(trainingDisplay: display))
			enterConnect(app)
			signIn(app)
			assertDisplay(app, display)
			capture(test, app, name: "onboarding-\(display.rawValue)")
			switch display {
			case .profileRejected, .profileRequestRejected, .wellnessRejected:
				XCTAssertFalse(TutorialHarness.named(app, "connect.displayAction").exists)
				let again = TutorialHarness.named(app, "connect.signIn")
				TutorialHarness.scroll(app, to: again)
				again.tap()
				assertAda(app)
				TutorialHarness.wait(again, until: .absent)
				capture(test, app, name: "onboarding-\(display.rawValue)-corrected")
			case .profileUnavailable, .wellnessUnavailable:
				let retry = TutorialHarness.named(app, "connect.displayAction")
				TutorialHarness.wait(retry, until: .hittable)
				XCTAssertEqual(retry.label, "Try again")
				retry.tap()
				assertAda(app)
				XCTAssertFalse(TutorialHarness.named(app, "connect.signIn").exists)
				XCTAssertEqual(TutorialHarness.named(app, "connect.saved").label, "Saved")
				capture(test, app, name: "onboarding-\(display.rawValue)-recovered")
			case .profileOffline:
				let retry = TutorialHarness.named(app, "connect.displayAction")
				TutorialHarness.wait(retry, until: .hittable)
				XCTAssertEqual(retry.label, "Try again")
				retry.tap()
				assertDisplay(app, display)
				capture(test, app, name: "onboarding-\(display.rawValue)-still-offline")
			case .emptyWellness, .partialWellness:
				XCTAssertFalse(TutorialHarness.named(app, "connect.displayAction").exists)
			}
			finishOnboarding(app)
		}
	}

	static func signInLater(_ test: XCTestCase) {
		let app = XCUIApplication()
		let phrasebook = CatalogPhrasebook(tag: .fr)
		TutorialHarness.launch(app, language: "fr", locale: "fr_FR")
		enterConnect(app, language: .fr)
		let skip = TutorialHarness.named(app, "connect.skip")
		TutorialHarness.scroll(app, to: skip)
		skip.tap()
		startChatting(app, language: .fr)
		TutorialHarness.exchange(app, "fixture:training-data")
		TutorialHarness.waitForLabel(app, "I can discuss general training. Connect in Settings")
		capture(test, app, name: "skipped-training-data-unavailable")
		TutorialHarness.openCredentials(app)
		let signIn = TutorialHarness.named(app, "training.signIn")
		XCTAssertEqual(signIn.label, phrasebook.say(Catalog.connectSignIn))
		TutorialHarness.scroll(app, to: signIn)
		signIn.tap()
		TutorialHarness.waitForIdentifier(
			app, "training.saved", reading: phrasebook.say(Catalog.planViewEndedSaved))
		TutorialHarness.waitForIdentifier(app, "training.athlete", reading: "Ada Kovač")
		TutorialHarness.waitForIdentifier(
			app, "training.fitness",
			reading: phrasebook.say(Catalog.onboardingConnectFitness, ["value": "42"]))
		capture(test, app, name: "settings-signed-in-later")
		TutorialHarness.returnToChat(app)
		TutorialHarness.exchange(app, "fixture:training-data")
		TutorialHarness.waitForLabel(app, "I can read Ada Kovač's training profile and calendar.")
		TutorialHarness.waitForLabel(app, "I can discuss general training. Connect in Settings")
		capture(test, app, name: "connected-later-conversation-kept")
		TutorialHarness.relaunchKeepingStore(app)
		TutorialHarness.waitForLabel(app, "I can read Ada Kovač's training profile and calendar.")
	}

	static func assertDisclosure(_ app: XCUIApplication, prefix: String) {
		let phrasebook = CatalogPhrasebook(tag: .en)
		let signIn = TutorialHarness.named(app, "\(prefix).signIn")
		TutorialHarness.wait(signIn, until: .hittable)
		XCTAssertEqual(signIn.label, phrasebook.say(Catalog.connectSignIn))
		let disclosure = [
			("disclosure.data", Catalog.connectDisclosureData),
			("disclosure.ai", Catalog.connectDisclosureAi),
			("disclosure.revoke", Catalog.connectDisclosureRevoke),
			("privacy", Catalog.aboutPrivacyPolicy),
		]
		for (name, key) in disclosure {
			let element = TutorialHarness.named(app, "\(prefix).\(name)")
			TutorialHarness.wait(element, until: .hittable)
			XCTAssertEqual(element.label, phrasebook.say(key), name)
			XCTAssertLessThanOrEqual(element.frame.maxY, signIn.frame.minY, name)
		}
	}

	private static func enterConnect(_ app: XCUIApplication, language: LanguageTag = .en) {
		let phrasebook = CatalogPhrasebook(tag: language)
		TutorialHarness.waitForLabel(app, phrasebook.say(Catalog.onboardingNoticeHealth))
		TutorialHarness.named(app, "notice.continue").tap()
		let signIn = TutorialHarness.named(app, "connect.signIn")
		TutorialHarness.wait(signIn)
		XCTAssertEqual(signIn.label, phrasebook.say(Catalog.connectSignIn))
	}

	private static func signIn(_ app: XCUIApplication) {
		let signIn = TutorialHarness.named(app, "connect.signIn")
		TutorialHarness.scroll(app, to: signIn)
		signIn.tap()
		TutorialHarness.waitForIdentifier(app, "connect.saved", reading: "Saved")
	}

	private static func assertDisplay(_ app: XCUIApplication, _ display: FixtureTrainingDisplay) {
		let notice: CatalogKey?
		switch display {
		case .profileRejected: notice = Catalog.connectErrorRejected
		case .profileRequestRejected: notice = Catalog.coachErrorIntervalsCredentials
		case .profileUnavailable, .profileOffline: notice = Catalog.connectErrorProfileUnavailable
		case .wellnessRejected: notice = Catalog.connectErrorWellnessRejected
		case .wellnessUnavailable: notice = Catalog.connectErrorWellnessUnavailable
		case .emptyWellness: notice = Catalog.connectWellnessEmpty
		case .partialWellness: notice = nil
		}
		if let notice {
			TutorialHarness.waitForIdentifier(
				app, "connect.notice",
				reading: CatalogPhrasebook(tag: .en).say(notice, ["service": "intervals.icu"]))
		} else {
			TutorialHarness.waitForIdentifier(app, "connect.fitness", reading: "Fitness 42")
			XCTAssertFalse(TutorialHarness.named(app, "connect.notice").exists)
		}
		if display == .profileRejected || display == .profileRequestRejected
			|| display == .profileUnavailable || display == .profileOffline
		{
			XCTAssertFalse(TutorialHarness.named(app, "connect.athleteName").exists)
		} else {
			TutorialHarness.waitForIdentifier(app, "connect.athleteName", reading: "Ada Kovač")
		}
		if display != .partialWellness {
			XCTAssertFalse(TutorialHarness.named(app, "connect.fitness").exists)
		}
		XCTAssertFalse(TutorialHarness.named(app, "connect.fatigue").exists)
		XCTAssertFalse(TutorialHarness.named(app, "connect.form").exists)
	}

	private static func assertAda(_ app: XCUIApplication) {
		TutorialHarness.waitForIdentifier(app, "connect.athleteName", reading: "Ada Kovač")
		TutorialHarness.waitForIdentifier(app, "connect.fitness", reading: "Fitness 42")
		TutorialHarness.waitForIdentifier(app, "connect.fatigue", reading: "Fatigue 49")
		TutorialHarness.waitForIdentifier(app, "connect.form", reading: "Form -7")
	}

	private static func finishOnboarding(_ app: XCUIApplication) {
		let next = TutorialHarness.named(app, "connect.continue")
		TutorialHarness.scroll(app, to: next)
		next.tap()
		startChatting(app)
	}

	private static func startChatting(_ app: XCUIApplication, language: LanguageTag = .en) {
		TutorialHarness.wait(TutorialHarness.named(app, "starter.credits"))
		TutorialHarness.named(app, "starter.start").tap()
		TutorialHarness.agreeToProviderConsent(app, language: language)
		TutorialHarness.wait(TutorialHarness.named(app, "chat.composer"))
	}

	private static func capture(_ test: XCTestCase, _ app: XCUIApplication, name: String) {
		let luminance = TutorialHarness.meanLuminance(app.screenshot())
		XCTAssertGreaterThan(luminance, 0.4)
		TutorialHarness.attach(test, name: "\(name)-light", app: app)
	}
}
