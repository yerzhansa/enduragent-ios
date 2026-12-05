import EnduragentCoachFixtures
import Foundation
import Testing

@testable import EnduragentCoach

extension SwiftDataSuites {
	@Suite struct Ios101SweepTests {
		@Test func theLaunchAfterAn101ICloudDeleteErasesOnlyWhatWasPromisedDeleted() async throws {
			let rig = try await SweepRig()
			#expect(rig.device.erasureRun == nil)

			await rig.coach().finishUnconfirmedErasure(rig.device)

			#expect(
				try await rig.syncedTexts() == [SweepRig.whenTheRunBegan, SweepRig.sinceTheWipe])
			#expect(try await rig.deviceLocalCount() == 1)
			#expect(rig.storedMarker == nil)
		}

		@Test func aSweepThatFailsKeepsTheMarkerForTheNextLaunch() async throws {
			let rig = try await SweepRig()
			rig.records.failErasures = [.synced]
			let coach = await rig.coach()

			await coach.finishUnconfirmedErasure(rig.device)

			#expect(try await rig.syncedTexts() == SweepRig.everySyncedText)
			#expect(try await rig.deviceLocalCount() == 1)
			#expect(rig.device.unsweptRecordCutoff == SweepRig.began)
			#expect(
				coach.diagnostics.entries.contains {
					if case .erasureNotFinished(.deviceRecords, _) = $0.event { return true }
					return false
				})
		}
	}
}

private final class SweepRig: Sendable {
	static let phone = DeviceID(rawValue: "phone-after-the-wipe")
	static let reimported = DeviceID(rawValue: "phone-before-the-wipe")
	static let began = Date(timeIntervalSince1970: 1_000)
	static let promisedDeleted = "promised deleted"
	static let reimportedAfterTheSweep = "re-imported after the last sweep"
	static let whenTheRunBegan = "written as the run began"
	static let sinceTheWipe = "written since the wipe"
	static let everySyncedText = [
		reimportedAfterTheSweep, promisedDeleted, whenTheRunBegan, sinceTheWipe,
	]
	let suite: String
	let device: DeviceDefaults
	let records: FaultInjectingRecordLog

	init() async throws {
		suite = "icu.enduragent.tests.sweep.\(UUID().uuidString)"
		device = DeviceDefaults(suiteName: suite)
		records = FaultInjectingRecordLog(
			wrapping: try SwiftDataSuites.makeSwiftDataLog(deviceId: Self.phone))
		UserDefaults(suiteName: suite)?.set(
			["step": "iCloudPending", "began": Self.began], forKey: "enduragent.erasure")
		try await seed()
	}

	deinit {
		UserDefaults(suiteName: suite)?.removePersistentDomain(forName: suite)
	}

	private func seed() async throws {
		let cutoff = wallMs(Self.began)
		try await records.append(
			[
				storedRecord(
					device: Self.phone, wall: cutoff - 1,
					body: .synced(sampleUser(chatId: .main, text: Self.promisedDeleted))),
				storedRecord(
					device: Self.reimported, wall: cutoff - 2,
					body: .synced(sampleUser(chatId: .main, text: Self.reimportedAfterTheSweep))),
				storedRecord(
					device: Self.phone, wall: cutoff,
					body: .synced(sampleUser(chatId: .main, text: Self.whenTheRunBegan))),
				storedRecord(
					device: Self.phone, wall: cutoff + 1,
					body: .synced(sampleUser(chatId: .main, text: Self.sinceTheWipe))),
			], locality: .synced)
		try await records.append(
			[storedRecord(device: Self.phone, wall: cutoff - 3, body: .deviceLocal(sampleLocal()))],
			locality: .deviceLocal)
	}

	func coach() async -> Coach {
		await makeCoach(
			transport: FakeModelTransport { _ in
				ScriptedReply([.text("Noted."), .finish(reason: .stop)])
			}, store: records, consent: false)
	}

	func syncedTexts() async throws -> [String] {
		try await records.fetch(RecordQuery(scope: .everySynced)).records.map(messageText)
	}

	func deviceLocalCount() async throws -> Int {
		try await records.fetch(RecordQuery(scope: .everyDeviceLocal)).records.count
	}

	var storedMarker: Any? {
		UserDefaults(suiteName: suite)?.object(forKey: "enduragent.erasure")
	}
}
