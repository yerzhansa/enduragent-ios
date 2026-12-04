import Foundation

package struct IntervalsTransport: Sendable {
	package static let rateLimitRetries = 2
	package static let longestRateLimitWait: Duration = .seconds(20)

	private let session: URLSession
	private let clock: any Clock

	package init(session: URLSession, clock: any Clock) {
		self.session = session
		self.clock = clock
	}

	package func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
		for retries in 0..<Self.rateLimitRetries {
			let (data, response) = try await attempt(request)
			guard response.statusCode == 429,
				let wait = Self.rateLimitWait(after: response, retries: retries)
			else { return (data, response) }
			try await clock.sleep(for: wait)
		}
		return try await attempt(request)
	}

	private func attempt(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
		try Task.checkCancellation()
		let (data, response) = try await session.data(for: request)
		guard let http = response as? HTTPURLResponse else {
			throw IntervalsError(code: "network", details: "missing http response")
		}
		return (data, http)
	}

	private static func rateLimitWait(after response: HTTPURLResponse, retries: Int) -> Duration? {
		let hinted = RetryAfter.duration(in: OpenRouterHTTP.headers(of: response))
		let wait = hinted ?? .seconds(1 << retries)
		return wait <= longestRateLimitWait ? wait : nil
	}
}
