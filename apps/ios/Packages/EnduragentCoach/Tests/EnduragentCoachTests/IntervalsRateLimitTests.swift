import EnduragentCoachFixtures
import Foundation
import Synchronization
import Testing

@testable import EnduragentCoach

@Suite(.serialized) struct IntervalsRateLimitTests {
	let attempts = Attempts()

	@Test func aRateLimitedReadWaitsForRetryAfterThenReads() async throws {
		let clock = FixedClock(now: "1998-06-13T08:00:00+02:00", timeZone: "Europe/Amsterdam")
		let client = try client(clock: clock, retryAfter: "3", limitedAttempts: 1)
		let profile = try await client.profile()
		#expect(profile.id == "i1001")
		#expect(clock.slept == [.seconds(3)])
		#expect(attempts.count == 2)
	}

	@Test func withoutRetryAfterTheReadBacksOffThenGivesUpAsTemporarilyUnavailable() async throws {
		let clock = FixedClock(now: "1998-06-13T08:00:00+02:00", timeZone: "Europe/Amsterdam")
		let client = try client(clock: clock, retryAfter: nil, limitedAttempts: .max)
		await #expect(throws: IntervalsError(code: "http", details: "status 429", status: 429)) {
			_ = try await client.profile()
		}
		#expect(clock.slept == [.seconds(1), .seconds(2)])
		#expect(attempts.count == 3)
	}

	@Test func aRetryAfterLongerThanTwentySecondsIsReturnedWithoutWaiting() async throws {
		let clock = FixedClock(now: "1998-06-13T08:00:00+02:00", timeZone: "Europe/Amsterdam")
		let client = try client(clock: clock, retryAfter: "120", limitedAttempts: .max)
		await #expect(throws: IntervalsError.self) {
			_ = try await client.profile()
		}
		#expect(clock.slept.isEmpty)
		#expect(attempts.count == 1)
	}

	@Test func cancelingDuringTheWaitStopsWithoutAnotherRequest() async throws {
		let clock = HeldClock()
		let client = try client(clock: clock, retryAfter: "5", limitedAttempts: .max)
		let read = Task { try await client.profile() }
		try await clock.waitUntilHeld(.seconds(5))
		read.cancel()
		await #expect(throws: CancellationError.self) {
			_ = try await read.value
		}
		#expect(attempts.count == 1)
	}

	@Test func aRateLimitedTokenExchangeHonoursRetryAfter() async throws {
		let clock = FixedClock(now: "1998-06-13T08:00:00+02:00", timeZone: "Europe/Amsterdam")
		let session = stub(retryAfter: "4", limitedAttempts: 1) {
			Data(#"{"token_type":"Bearer","access_token":"icu-access"}"#.utf8)
		}
		let access = try await IntervalsTokens(session: session, clock: clock)
			.accessToken(code: "granted", verifier: "verifier")
		#expect(access == "icu-access")
		#expect(clock.slept == [.seconds(4)])
		#expect(attempts.count == 2)
	}

	private func client(clock: any Clock, retryAfter: String?, limitedAttempts: Int) throws
		-> IntervalsRESTClient
	{
		let athlete = try fixtureData("intervals-athlete")
		return IntervalsRESTClient(
			credential: .oauth(access: "icu-access"),
			session: stub(retryAfter: retryAfter, limitedAttempts: limitedAttempts) { athlete },
			clock: clock)
	}

	private func stub(
		retryAfter: String?, limitedAttempts: Int, answer: @escaping @Sendable () -> Data
	) -> URLSession {
		IntervalsRateLimitStub.reset()
		IntervalsRateLimitStub.responseHeaders = retryAfter.map { ["Retry-After": $0] } ?? [:]
		let attempts = attempts
		IntervalsRateLimitStub.handler = { _ in
			let attempt = attempts.next()
			return attempt <= limitedAttempts ? (429, Data()) : (200, answer())
		}
		return ephemeralSession(requestTimeout: 5, protocolClasses: [IntervalsRateLimitStub.self])
	}
}

final class Attempts: Sendable {
	private let made = Mutex(0)

	var count: Int { made.withLock { $0 } }

	func next() -> Int {
		made.withLock { count in
			count += 1
			return count
		}
	}
}
