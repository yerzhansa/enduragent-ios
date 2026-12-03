import XCTest

@MainActor
final class DifferentAthleteProof: XCTestCase {
	func testSettingsFlow() throws {
		try TrainingSettingsProofScreen.differentAthlete(self)
	}
}

@MainActor
final class SameAthleteRotationProof: XCTestCase {
	func testSettingsFlow() {
		TrainingSettingsProofScreen.sameAthlete(self)
	}
}

@MainActor
final class DisconnectProof: XCTestCase {
	func testSettingsFlow() throws {
		try TrainingSettingsProofScreen.disconnect(self)
	}

	func testOfflineDisconnectSaysAccessWasNotRevoked() throws {
		try TrainingSettingsProofScreen.disconnectOffline(self)
	}
}

@MainActor
final class ConnectAfterLaunchProof: XCTestCase {
	func testSettingsFlow() {
		TrainingSettingsProofScreen.connectLater(self)
	}
}

@MainActor
final class LegacyKeySignInProof: XCTestCase {
	func testOldKeyAsksToSignInAndKeepsTheConversation() throws {
		try TrainingSettingsProofScreen.legacyKey(self)
	}
}

@MainActor
final class CredentialTransactionProof: XCTestCase {
	func testSettingsFlow() throws {
		try TrainingSettingsProofScreen.deniedSignIn(self)
	}
}

@MainActor
final class UpgradeConnectionProof: XCTestCase {
	func testKeyFromBeforeTheVaultAsksToSignInThenReachesTheNextTurn() {
		let app = XCUIApplication()
		TutorialHarness.launchUpgrade(app, store: .preVault)
		TutorialHarness.wait(TutorialHarness.named(app, "chat.settings"))
		TutorialHarness.openRecords(app)
		let claims = TutorialHarness.recordRowLabels(app).filter { $0.hasPrefix("turnClaim ") }
		TutorialHarness.returnToChat(app)
		XCTAssertEqual(claims.count, 1)
		XCTAssertTrue(claims.allSatisfy { $0.hasSuffix(" unconnected") })
		TutorialHarness.openCredentials(app)
		TrainingSettingsProofScreen.assertSignInRequired(app)
		TutorialHarness.attach(self, name: "upgrade-item-sign-in-required", app: app)
		TrainingSettingsProofScreen.signIn(app)
		TutorialHarness.waitForIdentifier(app, "training.athlete", reading: "Ada Kovač")
		let account = TutorialHarness.connectedAccount(app)
		XCTAssertTrue(account.hasSuffix(":i1001"), "the signed-in connection reads \(account)")
		TutorialHarness.attach(self, name: "upgrade-item", app: app)
		TutorialHarness.returnToChat(app)
		TutorialHarness.exchange(app, TutorialHarness.remember)
		TutorialHarness.waitForLabel(app, TutorialHarness.rememberReply)
		XCTAssertEqual(TutorialHarness.lastClaimAccount(app), account)
	}
}

@MainActor
final class LockedKeychainProof: XCTestCase {
	func testLockedKeychainKeepsTheConversation() {
		let app = XCUIApplication()
		TutorialHarness.launch(app)
		TutorialHarness.completeOnboarding(app)
		TutorialHarness.exchange(app, TutorialHarness.weekQuestion)
		TutorialHarness.waitForLabel(app, TutorialHarness.weekReply)
		TutorialHarness.relaunchKeepingStore(app, keychain: .locked)
		TutorialHarness.waitForIdentifier(
			app, "chat.composer.notice", reading: TutorialHarness.locked)
		XCTAssertTrue(app.staticTexts[TutorialHarness.weekQuestion].exists)
		TutorialHarness.waitForLabel(app, TutorialHarness.weekReply)
		XCTAssertFalse(app.staticTexts[TutorialHarness.notice].exists)
		TutorialHarness.attach(self, name: "locked-keychain", app: app)
		TrainingStorageProofScreen.openTraining(app)
		TutorialHarness.waitForIdentifier(
			app, "training.notice", reading: TrainingStorageProofScreen.locked)
		XCTAssertEqual(TutorialHarness.named(app, "training.displayAction").label, "Try again")
		XCTAssertFalse(TutorialHarness.named(app, "training.signIn").exists)
		TrainingStorageProofScreen.assertNoSecrets(app)
		TutorialHarness.attach(self, name: "locked-training-storage", app: app)
		TutorialHarness.returnToChat(app)
		TutorialHarness.fixtureControl(app, "fixture.toggleKeychainLock")
		TutorialHarness.wait(TutorialHarness.named(app, "chat.composer.notice"), until: .absent)
		TutorialHarness.waitForLabel(app, TutorialHarness.weekReply)
		TutorialHarness.openCredentials(app)
		TutorialHarness.waitForIdentifier(app, "training.athlete", reading: "Ada Kovač")
		TutorialHarness.waitForIdentifier(app, "training.form", reading: "Form -7")
		TutorialHarness.attach(self, name: "unlocked-training-storage", app: app)
		TutorialHarness.returnToChat(app)
	}
}

final class StorageUnavailableProof: XCTestCase {
	func testUnreadableStoreShowsTheNotice() {
		let app = XCUIApplication()
		TutorialHarness.launch(app, arguments: FixtureArguments(store: .unreadable))
		TutorialHarness.wait(TutorialHarness.named(app, "launch.storageUnavailable"))
		TutorialHarness.waitForLabel(app, "Conversation history is temporarily unavailable.")
		TutorialHarness.waitForLabel(app, "Quit and reopen Enduragent.")
		XCTAssertEqual(app.state, .runningForeground)
		TutorialHarness.attach(self, name: "storage-unavailable", app: app)
	}
}

extension TutorialHarness {
	static func connectedAccount(_ app: XCUIApplication) -> String {
		returnToChat(app)
		openDebug(app)
		let connection = debugRow(app, "fixture.connection")
		let value = connection.label
		returnToChat(app)
		openCredentials(app)
		return value
	}

	static func lastClaimAccount(_ app: XCUIApplication) -> String? {
		openRecords(app)
		let claim = recordRowLabels(app).last { $0.hasPrefix("turnClaim ") }
		return claim?.split(separator: " ").last.map(String.init)
	}

	struct TrainingReceipt: Decodable {
		let key: String
		let athleteBWrites: Int
		let athleteBCalendarCalls: Int
		let signIns: Int
		let revoked: [String]
	}

	static func trainingReceipt(_ app: XCUIApplication) throws -> TrainingReceipt {
		returnToChat(app)
		openDebug(app)
		let row = debugRow(app, "fixture.peerReceipt")
		wait(
			until: { (row.value as? String ?? "waiting") != "waiting" },
			message: "the training receipt did not load")
		let raw = try XCTUnwrap(row.value as? String)
		returnToChat(app)
		return try JSONDecoder().decode(TrainingReceipt.self, from: Data(raw.utf8))
	}
}
