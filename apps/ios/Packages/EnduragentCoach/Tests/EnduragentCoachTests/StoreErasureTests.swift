import EnduragentCoachFixtures
import Foundation
import Testing

@testable import EnduragentCoach

extension SwiftDataSuites {
	@Suite struct StoreErasureTests {
		let phone = DeviceID(rawValue: "phone-a")
		let otherPhone = DeviceID(rawValue: "phone-b")

		@Test(arguments: RecordLogKind.allCases)
		func eraseDeletesEveryRowOfOneLocalityAcrossPages(kind: RecordLogKind) async throws {
			let log = try SwiftDataSuites.makeRecordLog(kind, deviceId: phone)
			let pages = SwiftDataRecordLog.erasePage * 2 + 1
			try await log.append(
				(0..<pages).map { index in
					storedRecord(
						device: index.isMultiple(of: 2) ? phone : otherPhone, wall: Int64(index),
						body: .synced(sampleUser(chatId: .main, text: "message \(index)")))
				}, locality: .synced)
			try await log.append(
				[storedRecord(device: phone, wall: 1, body: .deviceLocal(sampleLocal()))],
				locality: .deviceLocal)

			#expect(try await log.erase(.synced) == pages)
			#expect(try await log.fetch(RecordQuery(scope: .everySynced)).records.isEmpty)
			#expect(try await log.fetch(RecordQuery(scope: .everyDeviceLocal)).records.count == 1)
			#expect(try await log.erase(.synced) == 0)
			#expect(try await log.erase(.deviceLocal) == 1)
			#expect(try await log.fetch(RecordQuery(scope: .everyDeviceLocal)).records.isEmpty)
		}

		@Test func deleteEverythingRemovesEveryKeychainItemOfTheService() throws {
			let build9 = [
				"openRouterAccountKey/\(UUID().uuidString)", "accessSelection",
				"accessSelection/\(UUID().uuidString)",
			]
			let backing = FixtureSecretStoreBacking(
				items: [
					"openRouterKey": Data("legacy-credits-key".utf8),
					"appAccountToken": Data(UUID().uuidString.utf8),
				].merging(build9.map { ($0, Data("build-9-item".utf8)) }) { $1 })
			let store = ICloudKeychainStore(backing: backing)
			try store.storeIntervalsConnection(testConnection)
			try backing.installBuild9OpenRouterChoice(model: testModel, key: "legacy-account-key")

			try store.deleteEverything()
			try store.deleteEverything()

			#expect(try store.creditsAccount() == nil)
			#expect(try store.intervalsConnection() == nil)
			for account in build9 + ["openRouterKey", "openRouterAccountKey"] {
				#expect(try backing.copy(account: account) == nil)
			}
		}

		@Test func eraseFilesRemovesTheJournalTheKeptNoteTheCatalogAndSharedFiles() throws {
			let directory = try TestTemporaryFolders.make()
			try FileManager.default.createDirectory(
				at: directory, withIntermediateDirectories: true)
			let support = SupportService.fixture(directory: directory, app: .fixture)
			let cache = FileModelCatalogCache(directory: directory)
			try Data("{}\n".utf8).write(to: directory.appending(path: "diagnostics.jsonl"))
			try Data("{}\n".utf8).write(to: directory.appending(path: "diagnostics.jsonl.next"))
			try support.keptNotes.save(
				KeptNote(note: .first(try FeedbackText(validating: "Kept note")), phase: .ready))
			try cache.replaceAtomically(.fixture)
			_ = try support.shareFolder.write(
				Data("file".utf8), named: "diagnostics.json", id: fixedUlid(7))

			try support.eraseFiles()
			try cache.erase()
			try support.eraseFiles()
			try cache.erase()

			let left = try FileManager.default.contentsOfDirectory(atPath: directory.path)
			#expect(left == [support.shareFolder.directory.lastPathComponent])
			#expect(
				try FileManager.default.contentsOfDirectory(
					atPath: support.shareFolder.directory.path
				).isEmpty)
		}

		@Test func deviceDefaultsEraseEveryAppKeyAndTheMarker() throws {
			let suite = "icu.enduragent.tests.\(UUID().uuidString)"
			let defaults = try #require(UserDefaults(suiteName: suite))
			defer { defaults.removePersistentDomain(forName: suite) }
			let device = DeviceDefaults(suiteName: suite)
			defaults.set("phone-a", forKey: "enduragent.deviceId")
			defaults.set(true, forKey: "enduragent.onboardingCompleted")
			defaults.set("draft", forKey: "enduragent.draft.main.text")
			defaults.set("kept", forKey: "other.setting")
			let run = ErasureRun(
				progress: .erasingLocally(LocalErasure(credits: .kept)),
				began: Date(timeIntervalSince1970: 1_000), device: device)
			device.mark(run)
			#expect(device.erasureRun == run)

			device.erase()

			#expect(device.erasureRun == nil)
			#expect(defaults.object(forKey: "enduragent.erasure") == nil)
			#expect(defaults.string(forKey: "enduragent.deviceId") == nil)
			#expect(defaults.object(forKey: "enduragent.onboardingCompleted") == nil)
			#expect(defaults.string(forKey: "enduragent.draft.main.text") == nil)
			#expect(defaults.string(forKey: "other.setting") == "kept")
		}
	}
}
