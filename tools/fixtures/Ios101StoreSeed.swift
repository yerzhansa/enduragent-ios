import EnduragentCoachFixtures
import Foundation
import Testing

@testable import EnduragentCoach

@Suite(.serialized) struct Ios101StoreSeed {
	static let remember = "Remember that I ride with a group on Saturdays"
	static let memory = "Rides with a group on Saturdays."
	static let dailyNote = "HRV 42 ms, resting HR 51 bpm, slept 6 h 40 min."
	static let illness = "Head cold; resting HR up 6 bpm."
	static let summary =
		"Athlete reported HRV 42 ms and resting HR 51 bpm before the threshold block."

	@Test func generate() async throws {
		let destination = try #require(
			ProcessInfo.processInfo.environment["UPGRADE_STORE_DESTINATION"])
		let root = URL(filePath: destination, directoryHint: .isDirectory).appending(path: "filled")
		let log = SwiftDataRecordLog(
			deviceId: DeviceID(rawValue: "ios-1.0.1"),
			synced: try ModelContainerHandle.withoutCloudKit(
				storeURL: root.appending(path: ModelContainerHandle.syncedStoreFileName)),
			local: try ModelContainerHandle.withoutCloudKit(
				storeURL: root.appending(path: ModelContainerHandle.localStoreFileName)))
		let turns = PlanTurns()
		let settled = turns.clock.now
		let coach = await turns.coach(over: log)
		try await coach.setLanguage(.fixed(.fr))
		try await coach.setSession(
			SessionSettings(
				historyBudgetRatio: try HistoryBudgetRatio(0.5), contextWindowOverride: nil))
		turns.script([
			.toolCall(
				name: ToolName.memoryWrite.rawValue,
				arguments:
					#"{"type":"memory","section":"schedule","content":"\#(Self.memory)"}"#),
			.finish(reason: .toolCalls), .text("Noted."), .finish(reason: .stop),
		])
		_ = try await coach.sendAndSettle(Self.remember)
		turns.script([
			.toolCall(
				name: ToolName.memoryWrite.rawValue,
				arguments: #"{"type":"daily","content":"\#(Self.dailyNote)"}"#),
			.toolCall(
				name: ToolName.ledgerAppend.rawValue,
				arguments:
					#"{"date":"1998-06-14","kind":"illness","text":"\#(Self.illness)"}"#),
			.finish(reason: .toolCalls), .text("Logged."), .finish(reason: .stop),
		])
		_ = try await coach.sendAndSettle("My HRV was 42 ms and resting HR 51 this morning")
		_ = try await turns.reply(
			after: [[turns.prepareWorkouts()]], on: coach, asking: "Add a strength session")
		let review = try #require(try await coach.desk.snapshot(chat: .main))
		#expect(await coach.decide(.presented(review.ref), in: .main) == .presentationRecorded)
		let armed = try #require(try await coach.desk.snapshot(chat: .main))
		guard case .armed(.approveOrCancel, let approve) = armed.controls else {
			Issue.record("the first workout review offers \(armed.controls)")
			return
		}
		guard case .completed = await coach.decide(.approve(approve), in: .main) else {
			Issue.record("the first workout review did not complete")
			return
		}
		let saved = try await turns.prepareAndArm(PlanTurns.threshold, on: coach)
		#expect(await coach.decide(.save(saved), in: .main) == .saved)
		let kept = try #require(
			try await log.fetch(RecordQuery(scope: .synced([.userMessage]))).records.last?.ulid)
		let zone = try #require(IANATimeZone(identifier: "Europe/Ljubljana"))
		let stamp = OperationStamp(
			operation: .debugSample(DebugSampleID(ulid: await coach.ledger.nextULID())),
			attempt: AttemptID(ulid: await coach.ledger.nextULID()),
			binding: ActionBinding(account: .unconnected, zone: zone))
		_ = try await coach.ledger.commit(
			synced: [
				.windowStart(
					WindowStartBody(chatId: .main, firstIncludedUlid: kept, reason: .trim)),
				.compactionSummary(CompactionSummaryBody(chatId: .main, markdown: Self.summary)),
				.coachReplyLanguage(CoachReplyLanguageBody(tag: .fr)),
			], stamp: stamp)

		#expect(turns.clock.now == settled)
		let records = try await log.fetch(RecordQuery(scope: .everySynced)).records
		let kinds = Set(
			records.compactMap { record -> SyncedKind? in
				guard case .synced(let body) = record.body else { return nil }
				return body.kind
			})
		let expected: Set<SyncedKind> = [
			.userMessage, .attemptQuestion, .turnSettled, .windowStart, .compactionSummary,
			.memorySection, .dailyNote, .ledgerEvent, .journal, .coachReplyLanguage,
			.reviewOutcome, .sessionSettings, .languagePreference, .savedPlan,
		]
		#expect(kinds.isSuperset(of: expected))
	}
}
