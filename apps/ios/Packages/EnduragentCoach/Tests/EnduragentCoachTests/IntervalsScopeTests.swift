import EnduragentCoachFixtures
import Foundation
import Synchronization
import Testing

@testable import EnduragentCoach

extension IntervalsRESTClientTests {
	static let grantingScope: [String: String] = [
		"GET /api/v1/athlete/0": "SETTINGS:READ",
		"GET /api/v1/athlete/0/wellness": "WELLNESS:READ",
		"GET /api/v1/athlete/0/activities": "ACTIVITY:READ",
		"GET /api/v1/activity/i1234567": "ACTIVITY:READ",
		"GET /api/v1/activity/i1234567/streams.json": "ACTIVITY:READ",
		"GET /api/v1/athlete/0/events": "CALENDAR:WRITE",
		"GET /api/v1/athlete/0/events/42": "CALENDAR:WRITE",
		"POST /api/v1/athlete/0/events/bulk": "CALENDAR:WRITE",
		"PUT /api/v1/athlete/0/events/42": "CALENDAR:WRITE",
		"DELETE /api/v1/athlete/0/events/42": "CALENDAR:WRITE",
	]

	@Test func signInAsksForExactlyTheScopesThatGrantEveryTrainingRequest() async throws {
		let client = try makeClient(credential: .oauth(access: "scoped"))
		let answer = try #require(IntervalsURLProtocolStub.handler)
		let sent = Mutex<[String]>([])
		IntervalsURLProtocolStub.handler = { request in
			sent.withLock { $0.append("\(request.httpMethod ?? "") \(request.url?.path ?? "")") }
			return try answer(request)
		}
		let activity = try #require(ActivityID(rawValue: "i1234567"))
		_ = try await client.profile()
		_ = try await client.wellness(in: .day("1998-06-13"))
		_ = try await client.activities(in: .day("1998-06-13"))
		_ = try await client.activity(activity)
		_ = try await client.streams(of: activity, channels: .standard)
		_ = try await client.listEvents(in: .day("1998-06-14"))
		_ = try await client.fetchEvent(id: EventID(rawValue: 42))
		for kind in IntervalsWriteTests.Kind.allCases {
			_ = await client.write(try IntervalsWriteTests().write(kind))
		}
		let requests = sent.withLock { $0 }
		let granted = try requests.map { request in
			try #require(Self.grantingScope[request], "\(request) has no granting scope")
		}
		#expect(Set(requests) == Set(Self.grantingScope.keys))
		#expect(
			Set(granted) == Set(IntervalsSignInPolicy.scope.split(separator: ",").map(String.init)))
	}
}
