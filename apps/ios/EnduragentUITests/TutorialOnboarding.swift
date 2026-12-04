import EnduragentCoach
import XCTest

extension TutorialHarness {
	static func completeOnboarding(
		_ app: XCUIApplication, language: LanguageTag = .en, captureSetup: () -> Void = {}
	) {
		let phrasebook = CatalogPhrasebook(tag: language)
		let signIn = named(app, "connect.signIn")
		guard waitForProgress(app, to: "the connect step opening", until: { signIn.exists }) else {
			return
		}
		scroll(app, to: signIn)
		signIn.tap()
		wait(named(app, "connect.athleteName"))
		XCTAssertEqual(named(app, "connect.athleteName").label, "Ada Kovač")
		wait(named(app, "connect.fitness"))
		XCTAssertEqual(
			named(app, "connect.fitness").label,
			phrasebook.say(Catalog.onboardingConnectFitness, ["value": "42"]))
		wait(named(app, "connect.fatigue"))
		XCTAssertEqual(
			named(app, "connect.fatigue").label,
			phrasebook.say(Catalog.onboardingConnectFatigue, ["value": "49"]))
		wait(named(app, "connect.form"))
		XCTAssertEqual(
			named(app, "connect.form").label,
			phrasebook.say(Catalog.onboardingConnectForm, ["value": "-7"]))
		captureSetup()
		named(app, "connect.continue").tap()
		wait(named(app, "starter.credits"))
		XCTAssertEqual(
			named(app, "starter.credits").label,
			phrasebook.say(Catalog.creditsBalance, count: 200, ["formattedCount": "200"]))
		named(app, "starter.start").tap()
		agreeToProviderConsent(app, language: language)
		wait(named(app, "chat.composer"))
		wait(named(app, "chat.welcome"))
	}

	static func isOnConnectStep(_ app: XCUIApplication) -> Bool {
		named(app, "connect.skip").exists || named(app, "connect.continue").exists
	}

	static func startUnconnected(_ app: XCUIApplication) {
		let skip = named(app, "connect.skip")
		wait(skip)
		skip.tap()
		let start = named(app, "starter.start")
		wait(start)
		start.tap()
		agreeToProviderConsent(app)
	}

	static func agreeToProviderConsent(
		_ app: XCUIApplication, language: LanguageTag = .en,
		recipient: (model: String, provider: String)? = nil
	) {
		let phrasebook = CatalogPhrasebook(tag: language)
		let variables =
			recipient.map { ["model": $0.model, "provider": $0.provider] }
			?? ["model": "DeepSeek V4.1 Flash", "provider": "DeepInfra"]
		let accept = named(app, "consent.accept")
		wait(accept)
		XCTAssertEqual(
			named(app, "consent.body").label,
			phrasebook.say(Catalog.onboardingConsentBody, variables))
		XCTAssertEqual(accept.label, phrasebook.say(Catalog.onboardingConsentAccept))
		XCTAssertEqual(
			named(app, "consent.health").label, phrasebook.say(Catalog.onboardingConsentHealth))
		XCTAssertEqual(
			named(app, "consent.privacy").label, phrasebook.say(Catalog.aboutPrivacyPolicy))
		XCTAssertTrue(named(app, "consent.decline").exists)
		accept.tap()
		wait(named(app, "chat.composer"))
	}

}
