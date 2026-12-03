import EnduragentCoachFixtures
import Foundation
import Security
import Testing

@testable import EnduragentCoach

extension CredentialVaultTests {
	@Test(arguments: [
		(FakeIntervalsSignIn.Outcome.denied, IntervalsSignInFailure.denied, "signInDenied"),
		(.unreachable, .unreachable, "signInUnreachable"),
		(.forgedState, .rejected, "signInFailed"),
	])
	func aSignInThatDoesNotFinishKeepsTheConnectionAndSaysWhy(
		next: FakeIntervalsSignIn.Outcome, failure: IntervalsSignInFailure, notice: String
	) async throws {
		let secrets = keyedSecrets()
		let coach = await coach(secrets)
		signIn.next = next
		let outcome = await coach.changeTraining(.signIn)
		#expect(outcome == .failedPreviousKept(.signIn(failure), previous: nil))
		#expect(outcome.saveNotice?.key.rawValue == "connect.error.\(notice)")
		#expect(try secrets.intervalsConnection() == testConnection)
		#expect(signIn.revoked.isEmpty)
		#expect(
			try await claimAccount(after: "Is Thursday on?", on: coach) == account(testConnection))
	}

	@Test func anAthleteSwitchWaitsForConfirmationAndCancelRevokesTheUnusedGrant() async throws {
		let secrets = keyedSecrets()
		let vault = vault(secrets)
		let current = try #require(testConnection.resolvedAthlete)
		let new = try #require(IntervalsAthleteID(rawValue: "i2002"))
		signIn.next = .grants(access: "other-athlete")

		#expect(
			await vault.change(.signIn, boundWork: { true })
				== .refused(.differentAthlete(current: current, new: new)))
		#expect(try secrets.intervalsConnection() == testConnection)
		#expect(signIn.revoked.isEmpty)
		guard case .kept = await vault.change(.keep, boundWork: { true }) else {
			Issue.record("expected Cancel to keep the current athlete")
			return
		}
		#expect(signIn.revoked == ["other-athlete"])
		#expect(try secrets.intervalsConnection() == testConnection)

		#expect(
			await vault.change(.signIn, boundWork: { true })
				== .refused(.differentAthlete(current: current, new: new)))
		guard
			case .replaced(let summary, _) = await vault.change(
				.confirmAthleteSwitch, boundWork: { true })
		else {
			Issue.record("expected the confirmed switch to replace the connection")
			return
		}
		#expect(summary.athleteName == "Bo Lind")
		#expect(try secrets.intervalsConnection()?.credential == .oauth(access: "other-athlete"))
		#expect(signIn.revoked == ["other-athlete", "icu-test-key"])
		#expect(signIn.requests.count == 2)
	}

	@Test func signingInAgainAsTheSameAthleteLeavesTheNewGrantInPlace() async throws {
		let secrets = keyedSecrets()
		let coach = await coach(secrets)
		guard case .replaced = await coach.signIn(as: "icu-renewed", through: signIn) else {
			Issue.record("expected the renewed sign-in to replace the connection")
			return
		}
		#expect(try secrets.intervalsConnection()?.credential == .oauth(access: "icu-renewed"))
		#expect(signIn.revoked.isEmpty)
	}

	@Test(arguments: [
		(IntervalsCredential?.none, "icu-first", ["icu-first"]),
		(.oauth(access: "icu-test-key"), "other-athlete", ["other-athlete"]),
		(.oauth(access: "icu-test-key"), "icu-renewed", [String]()),
		(.oauth(access: "icu-test-key"), "icu-offline", []),
		(.apiKey("icu-old-key"), "icu-renewed", ["icu-renewed"]),
	])
	func aGrantThatCannotBeSavedIsRevokedUnlessItMayBeTheKeptAthletes(
		kept: IntervalsCredential?, access: String, revoked: [String]
	) async throws {
		let backing = FixtureSecretStoreBacking()
		let secrets = ICloudKeychainStore(backing: backing)
		let connection = kept.map {
			IntervalsConnection(
				id: testConnection.id, credential: $0, selection: .keyOwner,
				resolvedAthlete: testConnection.resolvedAthlete)
		}
		if let connection { try secrets.storeIntervalsConnection(connection) }
		let vault = vault(secrets)
		backing.failWrites(CredentialSlot.intervalsConnection.rawValue, with: errSecNotAvailable)
		signIn.next = .grants(access: access)
		let outcome = await vault.change(.signIn, boundWork: { false })
		guard case .failedPreviousKept(.secureStorage(.secureStorageUnavailable), _) = outcome
		else {
			Issue.record("expected the unsaved sign-in to keep what was saved, got \(outcome)")
			return
		}
		#expect(signIn.revoked == revoked)
		#expect(try secrets.intervalsConnection() == connection)
	}

	@Test(arguments: [IntervalsConnectionChange.signIn, .disconnect])
	func aNewSignInOrDisconnectWhileASwitchWaitsRevokesTheWaitingGrant(
		change: IntervalsConnectionChange
	) async throws {
		let secrets = keyedSecrets()
		let vault = vault(secrets)
		signIn.next = .grants(access: "other-athlete")
		guard case .refused = await vault.change(.signIn, boundWork: { true }) else {
			Issue.record("expected the switch to wait for confirmation")
			return
		}
		signIn.next = .canceled
		_ = await vault.change(change, boundWork: { true })
		#expect(signIn.revoked.first == "other-athlete")
		guard case .kept = await vault.change(.confirmAthleteSwitch, boundWork: { true }) else {
			Issue.record("expected nothing left to confirm")
			return
		}
		#expect(try secrets.intervalsConnection()?.credential != .oauth(access: "other-athlete"))
	}

	@Test func aSignInOverAConnectionChangedElsewhereRevokesItsGrantAndKeepsTheOtherAthlete()
		async throws
	{
		let secrets = keyedSecrets()
		let ada = self.ada
		let gate = ada.hold(.profile)
		let vault = testVault(
			secrets, training: TrainingService { _, _ in ada }, clock: clock, signIn: signIn)
		let elsewhere = IntervalsConnection(
			id: ConnectionID(), credential: .oauth(access: "elsewhere"), selection: .keyOwner,
			resolvedAthlete: try #require(IntervalsAthleteID(rawValue: "i2002")))
		signIn.next = .grants(access: "icu-renewed")
		let change = Task { await vault.change(.signIn, boundWork: { false }) }
		try #require(
			try await beforeDeadline(within: .hangGuard, onTimeout: { change.cancel() }) {
				await gate.waitUntilEntered()
			} != nil)
		try secrets.storeIntervalsConnection(elsewhere)
		await gate.release()
		guard case .kept = await change.value else {
			Issue.record("expected the sign-in to keep the connection saved elsewhere")
			return
		}
		#expect(signIn.revoked == ["icu-renewed"])
		#expect(try secrets.intervalsConnection() == elsewhere)
	}

	@Test func disconnectOfflineRemovesTheTokenAndSaysRevocationIsUnconfirmed() async throws {
		let secrets = keyedSecrets()
		let coach = await coach(secrets)
		signIn.revocation = .offline
		let outcome = await coach.changeTraining(.disconnect)
		#expect(outcome == .disconnected(.notConfirmed))
		#expect(outcome.saveNotice?.key == Catalog.settingsTrainingDisconnectedNotRevoked)
		#expect(try secrets.intervalsConnection() == nil)
		#expect(try await coach.refreshedStatus().training == .unconnected)
	}

	@Test func disconnectThatCannotDeleteTheTokenKeepsItAndRevokesNothing() async throws {
		let backing = FixtureSecretStoreBacking()
		let secrets = keyedSecrets(backing: backing)
		let coach = await coach(secrets)
		backing.failWrites(CredentialSlot.intervalsConnection.rawValue, with: errSecNotAvailable)
		let outcome = await coach.changeTraining(.disconnect)
		guard case .failedPreviousKept(.secureStorage(.secureStorageUnavailable), _) = outcome
		else {
			Issue.record("expected the failed delete to keep the connection, got \(outcome)")
			return
		}
		#expect(try secrets.intervalsConnection() == testConnection)
		#expect(signIn.revoked.isEmpty)
	}
}
