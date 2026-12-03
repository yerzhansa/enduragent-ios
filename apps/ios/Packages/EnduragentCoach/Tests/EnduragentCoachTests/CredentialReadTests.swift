import EnduragentCoachFixtures
import Foundation
import Security
import Testing

@testable import EnduragentCoach

extension CredentialVaultTests {
	@Test func replyUsesTheStoredAccessAndTrainingKeys() async throws {
		let memory = FixtureSecretStoreBacking()
		let store = ICloudKeychainStore(backing: memory)
		try store.storeCreditsAccount(CreditsAccount(appAccountToken: UUID(), key: testKey))
		try store.storeIntervalsConnection(testConnection)
		let coach = await coach(store)
		transport.respond = ScriptedReply.sequence(
			[.text("Thursday is on."), .finish(reason: .stop)], for: .chat,
			otherwise: transport.respond)
		#expect(replyText(try await coach.sendAndSettle("Is Thursday on?")) == "Thursday is on.")
		#expect(built.credentials.allSatisfy { $0 == testConnection.credential })
		#expect(!built.credentials.isEmpty)
		let claim = try await records.fetch(
			RecordQuery(scope: .deviceLocal([.turnClaim]), chatId: "main"))
		#expect(claim.records.last?.account == testConnection.account)
		#expect(transport.requests.last?.credential.secret == testKey)
	}

	@Test func lockedKeychainLogsNoDiagnostics() async throws {
		let memory = FixtureSecretStoreBacking()
		for account in [
			"creditsAccount", "intervalsCredential", "openRouterKey", "appAccountToken",
		] {
			memory.fail(account, with: errSecInteractionNotAllowed)
		}
		let coach = await coach(ICloudKeychainStore(backing: memory))
		let settled = try await coach.sendAndSettle("Is Thursday on?")
		#expect(failure(settled) == .model(.accessUnavailable(.secureStorageLocked)))
		#expect(coach.diagnostics.entries.isEmpty)
		let status = try await coach.refreshedStatus()
		#expect(status.setup == .accessTemporarilyUnavailable(.secureStorageLocked))
		#expect(status.training == .unavailable(.secureStorageLocked))
		#expect(coach.diagnostics.entries.isEmpty)
		#expect(transport.requests.isEmpty)
	}

	@Test func lockedStoreReportsSecureStorageLocked() async throws {
		let backing = FixtureSecretStoreBacking()
		let secrets = keyedSecrets(backing: backing)
		backing.locked = true
		await #expect(throws: AccessUnavailable.secureStorageLocked) {
			try await vault(secrets).modelAccess(builtInModel: testModel)
		}
		let status = try await coach(secrets).refreshedStatus()
		#expect(status.setup == .accessTemporarilyUnavailable(.secureStorageLocked))
		#expect(status.training == .unavailable(.secureStorageLocked))
		#expect(status.notice?.key == Catalog.accessErrorLocked)
		#expect((status.notice?.actions ?? []).isEmpty)
	}

	@Test func malformedItemReportsSlotWithoutContent() async throws {
		let memory = FixtureSecretStoreBacking(items: [
			CredentialSlot.creditsAccount.rawValue: Data([0xFF, 0xFE, 0xFD]),
			CredentialSlot.intervalsConnection.rawValue: Data(
				#"{"credential":"sk-or-v0-leaked-content"}"#.utf8),
		])
		let diagnostics = DiagnosticsLog(clock: clock)
		let vault = CredentialVault(
			store: ICloudKeychainStore(backing: memory), training: training, clock: clock,
			ledger: Ledger(log: InMemoryRecordLog(), clock: clock, diagnostics: diagnostics),
			diagnostics: diagnostics, signIn: FakeIntervalsSignIn().service())
		await #expect(throws: AccessUnavailable.malformedStoredCredential(.creditsAccount)) {
			try await vault.modelAccess(builtInModel: testModel)
		}
		do {
			_ = try await vault.trainingConnection()
			Issue.record("expected a malformed intervals item")
		} catch {
			#expect(error == .malformedStoredCredential(.intervalsConnection))
			#expect(!String(describing: error).contains("leaked"))
		}
		#expect(
			diagnostics.entries.map(\.event) == [
				.secureStorageFailed(
					.creditsAccount, failure: KeychainStoreError.keychain(errSecDecode)),
				.secureStorageFailed(
					.intervalsConnection, failure: KeychainStoreError.keychain(errSecDecode)),
			])
	}

	@Test func malformedKeyFailsTheTurnAndTheFailureSurvivesRelaunch() async throws {
		let memory = FixtureSecretStoreBacking(items: [
			CredentialSlot.creditsAccount.rawValue: Data([0xFF, 0xFE, 0xFD])
		])
		let keychain = ICloudKeychainStore(backing: memory)
		let settled = try await coach(keychain).sendAndSettle("Is Thursday on?")
		guard case .failed(let failed) = settled else {
			Issue.record("expected a failed turn, got \(settled)")
			return
		}
		#expect(failed.notice?.key == Catalog.creditsErrorAccessRejected)
		let reopened = try #require(await coach(keychain).currentSnapshot(.main))
		#expect(reopened.turns.map(\.state) == [settled])
		#expect(transport.requests.isEmpty)
	}

	@Test func oldAPIKeyIsNeverSentAndSigningInReplacesItKeepingTheConversation() async throws {
		let legacy = ConnectionID()
		let memory = FixtureSecretStoreBacking(items: [
			CredentialSlot.intervalsConnection.rawValue: Data(
				#"{"id":"\#(legacy.rawValue.uuidString)","credential":{"apiKey":{"_0":"icu-old-key"}},"resolvedAthlete":"i1001"}"#
					.utf8)
		])
		let keychain = ICloudKeychainStore(backing: memory)
		try keychain.storeCreditsAccount(CreditsAccount(appAccountToken: UUID(), key: testKey))
		let coach = await coach(keychain)
		let status = try await coach.refreshedStatus()
		#expect(status.training == .unavailable(.intervalsSignInRequired))
		#expect(status.training.notice?.key == Catalog.connectErrorSignInRequired)
		#expect(status.training.offersSignIn)
		let failed = try await coach.sendAndSettle("Is Thursday on?")
		#expect(failure(failed) == .model(.accessUnavailable(.intervalsSignInRequired)))
		#expect(turnNotice(of: failed)?.key == Catalog.connectErrorSignInRequired)
		#expect(turnNotice(of: failed)?.actions == [.connectTraining])
		#expect(built.credentials.isEmpty)
		#expect(transport.requests.isEmpty)

		guard case .replaced = await coach.signIn(as: "icu-new-access", through: signIn) else {
			Issue.record("expected signing in to replace the old API key")
			return
		}
		let saved = try #require(try keychain.intervalsConnection())
		#expect(saved.credential == .oauth(access: "icu-new-access"))
		#expect(saved.resolvedAthlete == adaAthlete)
		let item = try #require(
			try memory.copy(account: CredentialSlot.intervalsConnection.rawValue))
		#expect(!String(decoding: item, as: UTF8.self).contains("icu-old-key"))
		#expect(signIn.revoked.isEmpty)
		#expect(built.credentials.allSatisfy { $0 == .oauth(access: "icu-new-access") })
		transport.respond = ScriptedReply.sequence(
			[.text("Thursday is on."), .finish(reason: .stop)], for: .chat,
			otherwise: transport.respond)
		#expect(replyText(try await coach.sendAndSettle("And Friday?")) == "Thursday is on.")
		#expect(await coach.transcript(.main).first == "Is Thursday on?")
	}

	@Test func disconnectingAnOldAPIKeyRemovesItWithoutCallingIntervals() async throws {
		let secrets = ICloudKeychainStore(backing: FixtureSecretStoreBacking())
		try secrets.storeIntervalsConnection(
			IntervalsConnection(
				id: ConnectionID(), credential: .apiKey("icu-old-key"), selection: .keyOwner,
				resolvedAthlete: adaAthlete))
		let coach = await coach(secrets)
		#expect(try await coach.refreshedStatus().training.canDisconnect)
		let outcome = await coach.changeTraining(.disconnect)
		#expect(outcome == .disconnected(.keyRemoved))
		#expect(outcome.saveNotice?.key == Catalog.settingsTrainingDisconnectedKeyRemoved)
		#expect(try secrets.intervalsConnection() == nil)
		#expect(signIn.revoked.isEmpty)
		#expect(built.credentials.isEmpty)
		#expect(try await coach.refreshedStatus().training == .unconnected)
	}
}
