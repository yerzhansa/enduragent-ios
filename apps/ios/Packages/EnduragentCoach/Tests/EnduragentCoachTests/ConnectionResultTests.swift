import EnduragentCoachFixtures
import Foundation
import Testing

@testable import EnduragentCoach

@Suite struct ConnectionResultTests {
	let client = FakeIntervalsClient(athleteName: "Ada", ftp: 250)
	let backing = FixtureSecretStoreBacking()
	let signIn = FakeIntervalsSignIn()
	let secrets: ICloudKeychainStore

	init() throws {
		secrets = ICloudKeychainStore(backing: backing)
		try secrets.storeCreditsAccount(CreditsAccount(appAccountToken: UUID(), key: testKey))
	}

	func coach() async -> Coach {
		await makeCoach(
			transport: FakeModelTransport(), intervals: client, store: InMemoryRecordLog(),
			secrets: secrets, signIn: signIn)
	}

	func failure(_ status: Int) -> IntervalsError {
		IntervalsError(code: "http", details: "synthetic private detail", status: status)
	}

	func summary(_ status: CoachStatus) throws -> IntervalsSummary {
		guard case .connected(let summary, _) = status.training else {
			throw TestWaitDeadlineExceeded()
		}
		return summary
	}

	func landed(in statuses: AsyncStream<CoachStatus>) async throws -> IntervalsSummary {
		try summary(
			try #require(
				try await statuses.status {
					guard case .connected(let summary, _) = $0.training else { return false }
					if case .failed = summary.profile { return true }
					guard case .available = summary.profile else { return false }
					return summary.wellness != .waiting
				}))
	}

	@Test func deniedSignInAndFailedWriteHaveSeparateSaveGuidanceAndKeepConnection() async throws {
		try secrets.storeIntervalsConnection(testConnection)
		let coach = await coach()
		let statuses = await coach.observeStatus()
		signIn.next = .denied
		let denied = await coach.changeTraining(.signIn)
		guard case .failedPreviousKept(.signIn(.denied), _) = denied else {
			Issue.record("Expected the denied sign-in to keep the connection, got \(denied)")
			return
		}
		#expect(denied.saveNotice?.key.rawValue == "connect.error.signInDenied")
		backing.failNextWrite = true
		let failed = await coach.signIn(as: "synthetic-new", through: signIn)
		#expect(failed.saveNotice?.key.rawValue == "connect.error.notSaved")
		guard case .failedPreviousKept = failed else {
			Issue.record("Expected the previous connection to survive")
			return
		}
		let previous = try #require(
			try await statuses.status {
				guard case .connected(let summary, _) = $0.training else { return false }
				return summary.connectionID == testConnection.id
			})
		#expect(try summary(previous).connectionID == testConnection.id)
		#expect(try secrets.intervalsConnection() == testConnection)
	}

	@Test(arguments: [
		(401, TrainingFailure.credentialRejected), (403, .credentialRejected),
		(422, .requestRejected), (408, .temporarilyUnavailable), (429, .temporarilyUnavailable),
		(503, .temporarilyUnavailable),
	])
	func profileFailureReportsSavedAndOffersTheRightAction(status: Int, expected: TrainingFailure)
		async throws
	{
		client.fail(.profile, with: failure(status))
		let coach = await coach()
		let statuses = await coach.observeStatus()
		let outcome = await coach.signIn(as: "synthetic-key", through: signIn)
		guard case .replaced(let receipt, _) = outcome else {
			Issue.record("Expected the nonempty key to be saved")
			return
		}
		#expect(outcome.saveNotice?.key == Catalog.planViewEndedSaved)
		let active = try #require(try secrets.intervalsConnection())
		let display = try await landed(in: statuses)
		#expect(receipt.connectionID == active.id)
		#expect(display.profile == .failed(expected))
		#expect(display.athleteName == nil)
		#expect(display.today == nil)
		#expect(display.action == (expected == .temporarilyUnavailable ? .retry(active.id) : nil))
		#expect(display.needsSignIn == (expected != .temporarilyUnavailable))
		#expect(
			display.notice?.key
				== (expected == .temporarilyUnavailable
					? CatalogKey(rawValue: "connect.error.profileUnavailable")
					: expected == .credentialRejected
						? Catalog.connectErrorRejected : Catalog.coachErrorIntervalsCredentials))
		#expect(client.count(of: .wellness) == 0)
		#expect(client.count(of: .profile) == 1)
	}

	@Test func networkProfileFailureRecoversUsingSavedKeyAndID() async throws {
		client.fail(.profile, with: IntervalsError.unreachable(URLError(.notConnectedToInternet)))
		let coach = await coach()
		let statuses = await coach.observeStatus()
		_ = await coach.signIn(as: "synthetic-key", through: signIn)
		let failed = try await landed(in: statuses)
		#expect(failed.profile == .failed(.noConnection))
		#expect(failed.notice?.key == Catalog.connectErrorProfileUnavailable)
		let active = try #require(try secrets.intervalsConnection())
		client.athlete = .cyclist(id: "i1001", name: "Ada", ftp: 250)
		client.restore(.profile)
		client.wellness = [.on("1998-06-13", [.fitness: 42])]
		client.restore(.wellness)
		await coach.retryTrainingDisplay(for: active.id)
		let recovered = try summary(try await coach.observedStatus())
		#expect(recovered.athleteName == "Ada")
		#expect(recovered.today?.fitness == 42)
		#expect(recovered.today?.fatigue == nil)
		#expect(recovered.today?.form == nil)
		let resolved = try #require(try secrets.intervalsConnection())
		#expect(resolved.id == active.id)
		#expect(resolved.credential == active.credential)
		#expect(resolved.resolvedAthlete?.rawValue == "i1001")
		#expect(client.count(of: .profile) == 2)
		#expect(client.count(of: .wellness) == 1)
	}

	@Test func wellnessRejectionKeepsAthleteWithoutRejectingSavedKey() async throws {
		client.fail(.wellness, with: failure(403))
		let coach = await coach()
		let statuses = await coach.observeStatus()
		let outcome = await coach.signIn(as: "synthetic-key", through: signIn)
		guard case .replaced = outcome else {
			Issue.record("Expected a saved connection")
			return
		}
		let display = try await landed(in: statuses)
		#expect(display.athleteName == "Ada")
		#expect(display.today == nil)
		#expect(display.notice?.key.rawValue == "connect.error.wellnessRejected")
		#expect(display.action == nil)
		#expect(display.needsSignIn)
		#expect(client.count(of: .profile) == 1)
	}

	@Test(arguments: [401, 403, 422, 408, 429, 503])
	func wellnessRetryReadsOnlyWellnessAndRetainsAthlete(status: Int) async throws {
		client.fail(.wellness, with: failure(503))
		let coach = await coach()
		let statuses = await coach.observeStatus()
		_ = await coach.signIn(as: "synthetic-key", through: signIn)
		let failed = try await landed(in: statuses)
		#expect(failed.notice?.key.rawValue == "connect.error.wellnessUnavailable")
		let active = try #require(try secrets.intervalsConnection())
		let profileReads = client.count(of: .profile)
		client.fail(.wellness, with: failure(status))
		await coach.retryTrainingDisplay(for: active.id)
		let retried = try summary(try await coach.observedStatus())
		#expect(retried.athleteName == "Ada")
		guard case .available(let profile) = retried.profile else {
			Issue.record("Expected the resolved athlete to remain")
			return
		}
		#expect(profile.athleteID.rawValue == "i1001")
		#expect(
			profile.wellness
				== .failed(
					[408, 429, 503].contains(status) ? .temporarilyUnavailable : .requestRejected))
		#expect(client.count(of: .profile) == profileReads)
		#expect(client.count(of: .wellness) == 2)
		#expect(try secrets.intervalsConnection() == active)
	}

	@Test(arguments: [
		[WellnessDay](), [.on("1998-06-13", [.fitness: 42])],
		[.on("1998-06-13")],
	])
	func wellnessRepresentsEmptyAndMissingValuesWithoutNumbers(days: [WellnessDay]) async throws {
		client.fail(.wellness, with: failure(503))
		let coach = await coach()
		let statuses = await coach.observeStatus()
		_ = await coach.signIn(as: "synthetic-key", through: signIn)
		let failed = try await landed(in: statuses)
		client.wellness = days
		client.restore(.wellness)
		await coach.retryTrainingDisplay(for: failed.connectionID)
		let display = try summary(try await coach.observedStatus())
		#expect(
			display.wellness
				== .available(
					days.first.map(IntervalsWellnessResult.day) ?? .noData(on: "1998-06-13")))
		#expect(display.today == days.first)
		#expect(display.today?.fatigue == nil)
		#expect(display.today?.form == nil)
		#expect(client.count(of: .profile) == 1)
		#expect(display.notice?.key.rawValue == (days.isEmpty ? "connect.wellness.empty" : nil))
	}

	@Test(arguments: [(50.0, 42.54, "7"), (42.0, 48.47, "-6"), (55.2, 42.1, "13")])
	func connectedFormIsRoundedToAWholeNumberOnce(fitness: Double, fatigue: Double, shown: String)
		async throws
	{
		client.wellness = [.on("1998-06-13", [.fitness: fitness, .fatigue: fatigue])]
		let coach = await coach()
		let statuses = await coach.observeStatus()
		_ = await coach.signIn(as: "synthetic-key", through: signIn)
		let today = try #require(try await landed(in: statuses).today)
		#expect(displayLocale().number(today.form, precision: .whole) == shown)
	}

	@Test func invalidOwnerIDNeverBecomesAnAvailableProfile() async throws {
		client.athlete = .cyclist(id: "0", name: "Unknown", ftp: 250)
		let coach = await coach()
		let statuses = await coach.observeStatus()
		_ = await coach.signIn(as: "synthetic-key", through: signIn)
		let display = try await landed(in: statuses)
		#expect(display.profile == .failed(.temporarilyUnavailable))
		#expect(client.count(of: .wellness) == 0)
	}
}
