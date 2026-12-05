import EnduragentCoach
import XCTest

@MainActor
final class Ios101UpgradeProof: XCTestCase {
	static let turns = [
		"Remember that I ride with a group on Saturdays",
		"My HRV was 42 ms and resting HR 51 this morning",
		"Add a strength session",
		"Save my plan",
	]
	static let seededRecords = [
		"memorySection": 1, "dailyNote": 1, "savedPlan": 1, "userMessage": 4,
	]

	func testA101ConversationAndMemoryStayOnThisIPhone() {
		let app = XCUIApplication()
		let french = CatalogPhrasebook(tag: .fr)
		TutorialHarness.launch(
			app, arguments: FixtureArguments(store: .ios101Filled, onboarded: true))
		TutorialHarness.agreeToProviderConsent(app, language: .fr)
		TutorialHarness.wait(
			TutorialHarness.named(app, "chat.turnProgress"), until: .value("turns 4 settled 4"))
		for turn in Self.turns {
			TutorialHarness.waitForLabel(app, turn)
		}
		TutorialHarness.attach(self, name: "upgrade-1.0.1-chat-light", app: app)

		TutorialHarness.openHistory(app)
		TutorialHarness.waitForLabel(app, french.say(Catalog.archiveEmpty))
		XCTAssertFalse(TutorialHarness.historyRows(app).firstMatch.exists)
		TutorialHarness.attach(self, name: "upgrade-1.0.1-history-light", app: app)
		TutorialHarness.returnToChat(app)

		TutorialHarness.openRecords(app)
		XCTAssertEqual(TutorialHarness.named(app, "records.device").label, "ios-1.0.1")
		for (kind, count) in Self.seededRecords {
			XCTAssertEqual(TutorialHarness.recordCount(app, kind), "\(kind) \(count)")
		}
	}
}
