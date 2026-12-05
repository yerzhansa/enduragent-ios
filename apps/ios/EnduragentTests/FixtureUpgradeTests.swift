import EnduragentCoach
import EnduragentCoachFixtures
import Foundation
import Testing

@testable import Enduragent

@MainActor
@Suite(FixtureTestScope()) struct FixtureUpgradeTests {
	@Test func preVaultPolicyCopiesTheCommittedStoreAndSeedsTheLegacyKey() throws {
		let store = try #require(FixtureStorePolicy(rawValue: "pre-vault-5de5c782"))
		var launch = AppTestFixture.active.launch
		launch.store = store
		let defaults = try launch.prepare()
		let source = try #require(Bundle.main.url(forResource: store.rawValue, withExtension: nil))
		for name in ["synced-records.store", "local-records.store"] {
			#expect(
				try Data(contentsOf: launch.directory.appending(path: name))
					== Data(contentsOf: source.appending(path: name)))
		}
		#expect(defaults.string(forKey: AppServices.deviceDefaultsKey) == "pre-vault-5de5c782")
		#expect(defaults.bool(forKey: ShellModel.onboardingCompletedKey))
		#expect(
			try String(
				contentsOf: launch.directory.appending(path: "secrets.json"), encoding: .utf8)
				== #"{"intervalsApiKey":"fixture-pre-vault-key"}"#)
		let secrets = try ICloudKeychainStore.fixture(directory: launch.directory).store
		#expect(try secrets.intervalsConnection()?.credential == .apiKey("fixture-pre-vault-key"))
		#expect(try secrets.intervalsConnection()?.selection == .keyOwner)
		#expect(try secrets.intervalsConnection()?.resolvedAthlete == nil)
	}

	@Test func launchFinishesTheICloudDeleteThat101LeftBeforeTheShellOpens() async throws {
		let fixture = AppTestFixture.active
		var launch = fixture.launch
		launch.store = try #require(FixtureStorePolicy(rawValue: "ios-1.0.1-filled"))
		let defaults = try launch.prepare()
		defaults.set(["step": "iCloudPending", "began": Date()], forKey: "enduragent.erasure")
		let services = try fixtureServices(launch, defaults: defaults)

		let launched = await AppLaunch.open(displayLocale: testLocaleResolver(languages: ["en"])) {
			_ in (services, defaults)
		}

		guard case .ready(let opened) = launched else {
			Issue.record("the launch with a 1.0.1 iCloud delete marker did not open")
			return
		}
		let model = fixture.own(opened)
		var snapshots = await services.coach.observe(.main).makeAsyncIterator()
		#expect(await snapshots.next()?.turns.isEmpty == true)
		#expect(defaults.object(forKey: "enduragent.erasure") == nil)
		#expect(model.yourData.phase == .idle)
	}
}
