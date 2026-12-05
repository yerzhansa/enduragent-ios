import CoreData
import EnduragentCoachFixtures
import Foundation
import SQLite3
import Synchronization
import Testing

@testable import EnduragentCoach

extension SwiftDataSuites {
	@Suite struct Ios101UpgradeTests {
		static let device = DeviceID(rawValue: "ios-1.0.1")
		static let seededRows = [
			"attemptQuestion": 4, "coachReplyLanguage": 1, "compactionSummary": 1, "dailyNote": 1,
			"journal": 1, "languagePreference": 1, "ledgerEvent": 1, "memorySection": 1,
			"provenance": 2, "reviewOutcome": 1, "savedPlan": 1, "sessionSettings": 1,
			"trainingIdentityObserved": 1, "turnSettled": 4, "userMessage": 4, "windowStart": 1,
			"planConfirmation": 3, "providerConsent": 1, "replyObserved": 4,
			"reviewPreparing": 1, "turnClaim": 4, "workoutReview": 4,
		]
		static let seededTurns = [
			"Remember that I ride with a group on Saturdays",
			"My HRV was 42 ms and resting HR 51 this morning",
			"Add a strength session",
			"Save my plan",
		]
		static let seededReplies = ["Noted.", "Logged.", "Ready.", "Ready."]
		static let memory = "Rides with a group on Saturdays."
		static let dailyNote = "HRV 42 ms, resting HR 51 bpm, slept 6 h 40 min."
		static let question = "Should I ride easy today?"
		static let answer = "Yes, keep it easy."

		@Test func upgradeKeepsEveryRecordOnThisPhoneAndWritesNothingToCloudKit() async throws {
			let events = CloudKitEvents()
			let observer = events.observe()
			defer { NotificationCenter.default.removeObserver(observer) }
			let directory = try Self.installFixture()
			let mirrored = MirroringTables(directory)
			let mirroredRows = try mirrored.rowCounts()
			#expect(!mirroredRows.isEmpty)

			let turns = PlanTurns()
			do {
				let store = try RecordStore.onDevice(deviceId: Self.device, directory: directory)
				let coach = await turns.coach(over: store.chain)
				let shown = try #require(await coach.currentSnapshot(.main))
				#expect(shown.turns.map(\.athleteText) == Self.seededTurns)
				#expect(shown.turns.map { replyText($0.state) } == Self.seededReplies)
				#expect(shown.plans.map(\.summary.name) == ["Threshold Block"])
				#expect(Self.outcomes(in: shown) == [.completed])
				#expect(await coach.languagePreference() == .fixed(.fr))
				let census = try await coach.recordSyncProbe().snapshot()
				#expect(census.skipped == 0)
				#expect(
					Dictionary(uniqueKeysWithValues: census.counts.map { ($0.kind, $0.count) })
						== Self.seededRows)

				turns.script([.text(Self.answer), .finish(reason: .stop)])
				let settled = try await coach.sendAndSettle(Self.question)
				#expect(replyText(settled) == Self.answer)
				let prompt = try #require(turns.transport.requests.last).messages.map(\.content)
					.joined(separator: "\n")
				#expect(prompt.contains("## schedule"))
				#expect(prompt.contains(Self.memory))
				#expect(prompt.contains(Self.dailyNote))
				await coach.lifecycle(.willTerminate)
			}
			#expect(try mirrored.rowCounts() == mirroredRows)

			let reopened = try RecordStore.onDevice(deviceId: Self.device, directory: directory)
			let coach = await turns.coach(over: reopened.chain)
			let shown = try #require(await coach.currentSnapshot(.main))
			#expect(shown.turns.map(\.athleteText) == Self.seededTurns + [Self.question])
			#expect(shown.turns.last.map { replyText($0.state) } == Self.answer)
			#expect(try mirrored.rowCounts() == mirroredRows)
			#expect(events.posted == 0)
		}

		private static func installFixture() throws -> URL {
			let source = try #require(
				Bundle.module.url(
					forResource: "filled", withExtension: nil, subdirectory: "Fixtures/ios-1.0.1"))
			let directory = try TestTemporaryFolders.make()
			try FileManager.default.copyItem(at: source, to: directory)
			return directory
		}

		private static func outcomes(in snapshot: ChatSnapshot) -> [ReviewOutcomeBody.Ending] {
			snapshot.notes.values.flatMap { $0 }.compactMap { note in
				guard case .outcome(let outcome) = note.content else { return nil }
				return outcome.ending
			}
		}
	}
}

private final class CloudKitEvents: Sendable {
	private let count = Mutex(0)

	func observe() -> any NSObjectProtocol {
		NotificationCenter.default.addObserver(
			forName: NSPersistentCloudKitContainer.eventChangedNotification, object: nil,
			queue: nil
		) { [self] _ in
			count.withLock { $0 += 1 }
		}
	}

	var posted: Int { count.withLock { $0 } }
}

private struct MirroringTables {
	let store: URL

	init(_ directory: URL) {
		store = directory.appending(path: ModelContainerHandle.syncedStoreFileName)
	}

	func rowCounts() throws -> [String: Int] {
		var handle: OpaquePointer?
		guard
			sqlite3_open_v2(store.path, &handle, SQLITE_OPEN_READWRITE, nil) == SQLITE_OK,
			let database = handle
		else {
			throw MirroringReadFailure(step: "open \(store.path)")
		}
		defer { sqlite3_close(database) }
		let tables = try strings(
			"SELECT name FROM sqlite_master WHERE type = 'table' AND name LIKE 'ANSCK%'",
			in: database)
		var counts: [String: Int] = [:]
		for table in tables {
			counts[table] = try count(#"SELECT count(*) FROM "\#(table)""#, in: database)
		}
		return counts
	}

	private func strings(_ sql: String, in database: OpaquePointer) throws -> [String] {
		try rows(sql, in: database) { statement in
			sqlite3_column_text(statement, 0).map { String(cString: $0) } ?? ""
		}
	}

	private func count(_ sql: String, in database: OpaquePointer) throws -> Int {
		let counted = try rows(sql, in: database) { Int(sqlite3_column_int64($0, 0)) }
		return try #require(counted.first)
	}

	private func rows<Value>(
		_ sql: String, in database: OpaquePointer, _ read: (OpaquePointer) -> Value
	) throws -> [Value] {
		var prepared: OpaquePointer?
		guard sqlite3_prepare_v2(database, sql, -1, &prepared, nil) == SQLITE_OK,
			let statement = prepared
		else {
			throw MirroringReadFailure(step: sql)
		}
		defer { sqlite3_finalize(statement) }
		var values: [Value] = []
		while true {
			switch sqlite3_step(statement) {
			case SQLITE_ROW: values.append(read(statement))
			case SQLITE_DONE: return values
			default: throw MirroringReadFailure(step: sql)
			}
		}
	}
}

private struct MirroringReadFailure: Error {
	let step: String
}
