import EnduragentCoachFixtures
import Foundation
import Testing

@testable import EnduragentCoach

@Suite struct DataErasureTests {
	@Test func aConfirmedRunDeletesEverythingAndClearsTheMarker() async throws {
		let rig = try await ErasureRig()
		let coach = rig.launch()

		let run = try await rig.begin(coach)
		#expect(rig.device.erasureRun?.progress == .askingCredits)
		#expect(await coach.continueErasure(run) == .done(.erased))

		try await rig.expectEverythingErased()
		#expect(rig.credits.calls == [.erase])
	}

	@Test(arguments: [
		(CreditsFailure.unauthorized as any Error, ErasureOutcome.creditsUnconfirmed),
		(CreditsFailure.rateLimited, .tryLater),
		(CreditsFailure.unavailable, .tryLater),
		(URLError(.notConnectedToInternet), .notStarted),
	])
	func anUnconfirmedCreditsErasureDeletesNothingAndSaysWhy(
		_ failure: any Error, _ outcome: ErasureOutcome
	) async throws {
		let rig = try await ErasureRig()
		rig.credits.eraseResult = .failure(failure)
		let coach = rig.launch()

		#expect(await coach.continueErasure(try await rig.begin(coach)) == outcome)

		#expect(rig.device.erasureRun == nil)
		try await rig.expectNothingErased()
		#expect(
			coach.diagnostics.entries.map(\.event).contains(
				.erasureNotStarted(FailureCode(failure))))
	}

	@Test func anAthleteWhoseRecordIsNotConfirmedCanDeleteEverythingElseAndIsToldWhatStayed()
		async throws
	{
		let rig = try await ErasureRig()
		rig.credits.eraseResult = .failure(CreditsFailure.unauthorized)
		let first = rig.launch()
		#expect(await first.continueErasure(try await rig.begin(first)) == .creditsUnconfirmed)

		let kept = try await rig.begin(first, .keepingCreditsRecord)
		try rig.fail(.keychain)
		guard case .notFinished(.keychain, _) = await first.continueErasure(kept) else {
			Issue.record("the stopped run did not report the Keychain step")
			return
		}
		try rig.recover(.keychain)

		let resumed = try #require(rig.device.erasureRun)
		#expect(await rig.launch().continueErasure(resumed) == .done(.kept))
		try await rig.expectEverythingErased()
		#expect(rig.credits.calls == [.erase])
	}

	@Test(arguments: ErasureStep.allCases)
	func aRunStoppedAtAStepResumesAfterRelaunchWithoutAskingCreditsAgain(_ step: ErasureStep)
		async throws
	{
		let rig = try await ErasureRig()
		let first = rig.launch()
		let run = try await rig.begin(first)
		try rig.fail(step)

		let stopped = await first.continueErasure(run)
		let saved = try #require(rig.device.erasureRun)
		#expect(stopped == .notFinished(step, resume: saved))
		#expect(
			first.diagnostics.entries.contains {
				if case .erasureNotFinished(step, _) = $0.event { return true }
				return false
			})

		try rig.recover(step)
		#expect(await rig.launch().continueErasure(saved) == .done(.erased))
		try await rig.expectEverythingErased()
		#expect(rig.credits.calls == [.erase])
	}

	@Test func aRunKilledBeforeCreditsAnsweredAsksCreditsAgainOnResume() async throws {
		let rig = try await ErasureRig()
		_ = try await rig.begin(rig.launch())

		let resumed = try #require(rig.device.erasureRun)
		#expect(await rig.launch().continueErasure(resumed) == .done(.erased))
		try await rig.expectEverythingErased()
		#expect(rig.credits.calls == [.erase])
	}

	@Test(arguments: [
		DeadMarker(["step": "iCloudPending"], dated: false),
		DeadMarker(["step": "iCloudConfirmed"], dated: true),
		DeadMarker(["step": "erasingLocally"], dated: true),
	])
	func aMarkerThatDecodesToNothingIsDroppedAtLaunchWithoutErasingAnything(_ dead: DeadMarker)
		async throws
	{
		let rig = try await ErasureRig()
		var marker: [String: Any] = dead.fields
		if dead.dated { marker["began"] = ErasureRig.began }
		rig.storeMarker(marker)
		#expect(rig.device.erasureRun == nil)

		await rig.launch().finishUnconfirmedErasure(rig.device)

		#expect(rig.storedMarker == nil)
		try await rig.expectNothingErased()
	}

	@Test(arguments: [
		LegacyRun(["step": "askingCredits"], resumes: .askingCredits, ends: .done(.erased)),
		LegacyRun.erasingLocally(.erased, iCloud: "notErased"),
		LegacyRun.erasingLocally(.erased, iCloud: "erasedUnconfirmed"),
		LegacyRun.erasingLocally(.erased, iCloud: "confirmed"),
		LegacyRun.erasingLocally(.kept, iCloud: "notErased"),
		LegacyRun.erasingLocally(.kept, iCloud: "erasedUnconfirmed"),
		LegacyRun.erasingLocally(.kept, iCloud: "confirmed"),
	])
	func aRunLeftBy101ResumesAndConvergesWhenRunTwice(_ legacy: LegacyRun) async throws {
		let rig = try await ErasureRig()
		var marker: [String: Any] = legacy.fields
		marker["began"] = ErasureRig.began
		rig.storeMarker(marker)
		await rig.launch().finishUnconfirmedErasure(rig.device)

		let resumed = try #require(rig.device.erasureRun)
		#expect(resumed.progress == legacy.resumes)
		#expect(resumed.began == ErasureRig.began)
		#expect(await rig.launch().continueErasure(resumed) == legacy.ends)
		#expect(await rig.launch().continueErasure(resumed) == legacy.ends)
		try await rig.expectEverythingErased()
	}

	@Test func aRunningTurnOrAnOpenMessageWindowRefusesToBegin() async throws {
		let rig = try await ErasureRig()
		let gate = FakeModelGate()
		rig.transport.respond = { _ in
			ScriptedReply([.text("Held"), .finish(reason: .stop)], gate: gate)
		}
		let window = HeldClock()
		let coach = await consentingCoach(rig.launch(coalescingClock: window))

		let turn = try #require(try await coach.send(draft("Hold this"), to: .main).acceptedTurn)
		try await window.waitUntilHeld(quickWindow.window)
		#expect(await coach.beginErasure(rig.device, .everything) == .busy)
		window.release(quickWindow.window)
		try await waitForArrival(at: gate)
		#expect(await coach.beginErasure(rig.device, .everything) == .busy)
		#expect(rig.device.erasureRun == nil)

		await gate.release()
		_ = try #require(await coach.settledState(of: turn, in: .main))
		guard case .begun = try await eventuallyBegins(coach, rig.device) else {
			Issue.record("the erasure did not begin after the turn settled")
			return
		}
		#expect(rig.device.erasureRun?.progress == .askingCredits)
	}

	private func waitForArrival(at gate: FakeModelGate) async throws {
		let deadline = ContinuousClock.now + TestWaitLimit.hangGuard.duration
		while await gate.arrivals == 0, ContinuousClock.now < deadline {
			try await Task.sleep(for: .milliseconds(10))
		}
		try #require(await gate.arrivals == 1)
	}

	private func eventuallyBegins(_ coach: Coach, _ device: DeviceDefaults) async throws
		-> ErasureStart
	{
		let deadline = ContinuousClock.now + TestWaitLimit.hangGuard.duration
		var start = await coach.beginErasure(device, .everything)
		while start == .busy, ContinuousClock.now < deadline {
			try await Task.sleep(for: .milliseconds(10))
			start = await coach.beginErasure(device, .everything)
		}
		return start
	}
}

private enum ErasureRigFailure: Error {
	case busy
}

struct DeadMarker: Sendable {
	let fields: [String: String]
	let dated: Bool

	init(_ fields: [String: String], dated: Bool) {
		self.fields = fields
		self.dated = dated
	}
}

struct LegacyRun: Sendable {
	let fields: [String: String]
	let resumes: ErasureProgress
	let ends: ErasureOutcome

	init(_ fields: [String: String], resumes: ErasureProgress, ends: ErasureOutcome) {
		self.fields = fields
		self.resumes = resumes
		self.ends = ends
	}

	static func erasingLocally(_ credits: CreditsRecordFate, iCloud: String) -> LegacyRun {
		LegacyRun(
			["step": "erasingLocally", "credits": credits.rawValue, "iCloud": iCloud],
			resumes: .erasingLocally(LocalErasure(credits: credits)), ends: .done(credits))
	}
}

private final class ErasureRig: Sendable {
	static let phone = DeviceID(rawValue: "phone-before-erasure")
	static let now = "1998-06-13T08:00:00+02:00"
	static let began = FixedClock(now: now, timeZone: "Europe/Amsterdam").now
	static let markerKey = "enduragent.erasure"
	let directory: URL
	let suite: String
	let device: DeviceDefaults
	let records: FaultInjectingRecordLog
	let backing: FixtureSecretStoreBacking
	let credits: FakeCreditsClient
	let transport: FakeModelTransport
	let support: SupportService

	init() async throws {
		directory = try TestTemporaryFolders.make()
		try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
		suite = "icu.enduragent.tests.erasure.\(UUID().uuidString)"
		device = DeviceDefaults(suiteName: suite)
		records = FaultInjectingRecordLog(wrapping: InMemoryRecordLog(deviceId: Self.phone))
		backing = FixtureSecretStoreBacking()
		credits = FakeCreditsClient()
		credits.eraseResult = .success(())
		transport = FakeModelTransport { _ in
			ScriptedReply([.text("Week summary"), .finish(reason: .stop)])
		}
		support = SupportService.fixture(directory: directory, app: .fixture)
		try seed()
		try await seedRecords()
	}

	deinit {
		UserDefaults(suiteName: suite)?.removePersistentDomain(forName: suite)
	}

	func launch(records: FaultInjectingRecordLog? = nil, coalescingClock: HeldClock? = nil)
		-> Coach
	{
		var ports = CoachPorts(
			records: RecordStore(log: records ?? self.records),
			secrets: ICloudKeychainStore(backing: backing),
			models: .scripted(
				transport, catalogSource: FakeModelCatalogSource(response: .offline),
				cacheDirectory: directory, catalog: .fixture),
			training: TrainingService { _, _ in FakeIntervalsClient(athleteName: "Ada", ftp: 250) },
			credits: .fake(credits), host: ImmediateExecutionHost(),
			clock: FixedClock(now: Self.now, timeZone: "Europe/Amsterdam"),
			support: support, intervalsSignIn: FakeIntervalsSignIn().service())
		ports.watchdogSleep = HeldClock().sleep
		if let coalescingClock { ports.coalescingSleep = coalescingClock.sleep }
		return Coach(
			sport: .cycling, ports: ports, builtInModel: testModel,
			displayLocale: testDisplayLocale, coalescing: quickWindow)
	}

	private func seed() throws {
		let store = ICloudKeychainStore(backing: backing)
		try store.storeCreditsAccount(CreditsAccount(appAccountToken: UUID(), key: testKey))
		try store.storeIntervalsConnection(testConnection)
		try backing.installBuild9OpenRouterChoice(model: testModel, key: "synthetic-openrouter-key")
		try support.journal.append(Data("{}\n".utf8))
		try support.keptNotes.save(
			KeptNote(note: .first(try FeedbackText(validating: "Kept note")), phase: .ready))
		try FileModelCatalogCache(directory: directory).replaceAtomically(.fixture)
		guard let defaults = UserDefaults(suiteName: suite) else {
			preconditionFailure("The test defaults suite cannot be opened")
		}
		defaults.set(Self.phone.rawValue, forKey: "enduragent.deviceId")
		defaults.set(true, forKey: "enduragent.onboardingCompleted")
		defaults.set("other", forKey: "other.setting")
	}

	func seedRecords() async throws {
		try await records.append(
			[
				storedRecord(
					device: Self.phone, wall: 1,
					body: .synced(sampleUser(chatId: .main, text: "synced"))),
				storedRecord(
					device: DeviceID(rawValue: "other-phone"), wall: 2,
					body: .synced(sampleUser(chatId: .main, text: "from another phone"))),
			], locality: .synced)
		try await records.append(
			[storedRecord(device: Self.phone, wall: 3, body: .deviceLocal(sampleLocal()))],
			locality: .deviceLocal)
	}

	func begin(_ coach: Coach, _ scope: ErasureScope = .everything) async throws -> ErasureRun {
		guard case .begun(let run) = await coach.beginErasure(device, scope) else {
			throw ErasureRigFailure.busy
		}
		return run
	}

	func storeMarker(_ marker: [String: Any]) {
		UserDefaults(suiteName: suite)?.set(marker, forKey: Self.markerKey)
	}

	var storedMarker: Any? {
		UserDefaults(suiteName: suite)?.object(forKey: Self.markerKey)
	}

	func fail(_ step: ErasureStep) throws {
		switch step {
		case .deviceRecords: records.failErasures = [.deviceLocal]
		case .files:
			try FileManager.default.setAttributes(
				[.posixPermissions: 0o500], ofItemAtPath: directory.path)
		case .keychain: backing.unavailable = true
		}
	}

	func recover(_ step: ErasureStep) throws {
		records.failErasures = []
		backing.unavailable = false
		try FileManager.default.setAttributes(
			[.posixPermissions: 0o700], ofItemAtPath: directory.path)
	}

	func expectEverythingErased() async throws {
		#expect(try await records.fetch(RecordQuery(scope: .everySynced)).records.isEmpty)
		#expect(try await records.fetch(RecordQuery(scope: .everyDeviceLocal)).records.isEmpty)
		let store = ICloudKeychainStore(backing: backing)
		#expect(try store.creditsAccount() == nil)
		#expect(try store.intervalsConnection() == nil)
		#expect(try backing.copy(account: "openRouterAccountKey") == nil)
		#expect(try backing.copy(account: CredentialSlot.accessSelection.rawValue) == nil)
		#expect(try support.journal.read() == nil)
		#expect(try support.keptNotes.load() == nil)
		#expect(try FileModelCatalogCache(directory: directory).load() == nil)
		let defaults = try #require(UserDefaults(suiteName: suite))
		#expect(defaults.string(forKey: "enduragent.deviceId") == nil)
		#expect(defaults.object(forKey: "enduragent.onboardingCompleted") == nil)
		#expect(defaults.string(forKey: "other.setting") == "other")
		#expect(storedMarker == nil)
	}

	func expectNothingErased() async throws {
		#expect(try await records.fetch(RecordQuery(scope: .everySynced)).records.count == 2)
		#expect(try await records.fetch(RecordQuery(scope: .everyDeviceLocal)).records.count == 1)
		let store = ICloudKeychainStore(backing: backing)
		#expect(try store.creditsAccount()?.key == testKey)
		#expect(try store.intervalsConnection() == testConnection)
		#expect(try support.keptNotes.load() != nil)
		#expect(try FileModelCatalogCache(directory: directory).load() != nil)
		let defaults = try #require(UserDefaults(suiteName: suite))
		#expect(defaults.string(forKey: "enduragent.deviceId") == Self.phone.rawValue)
	}
}
