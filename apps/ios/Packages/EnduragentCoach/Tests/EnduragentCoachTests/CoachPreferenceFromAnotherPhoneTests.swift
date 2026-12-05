import EnduragentCoachFixtures
import Foundation
import Testing

@testable import EnduragentCoach

@Suite struct CoachPreferenceFromAnotherPhoneTests {
	@Test func anotherPhonesLanguageShowsAtLaunchAndALocalChangeSurvivesReopening() async throws {
		let otherPhone = InMemoryRecordLog(deviceId: DeviceID(rawValue: "remote-phone"))
		let remote = await makeCoach(transport: FakeModelTransport(), store: otherPhone)
		try await remote.setLanguage(.fixed(.es))
		let store = InMemoryRecordLog()
		try await seed(
			store,
			try await otherPhone.fetch(RecordQuery(scope: .synced([.languagePreference]))).records)
		let coach = await makeCoach(transport: FakeModelTransport(), store: store)
		#expect(await coach.languagePreference() == .fixed(.es))
		#expect(try await coach.observedStatus().displayLocale.language == .es)
		try await coach.setLanguage(.automatic)
		let reopened = await makeCoach(transport: FakeModelTransport(), store: store)
		#expect(await reopened.languagePreference() == .automatic)
		let written = try await store.fetch(RecordQuery(scope: .synced([.languagePreference])))
		#expect(written.records.map(\.deviceId) == [otherPhone.deviceId, store.deviceId])
	}
}
