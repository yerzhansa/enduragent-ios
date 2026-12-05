import EnduragentCoachFixtures
import Foundation
import Testing

@testable import EnduragentCoach

@Suite(.serialized) struct IntervalsSignInTests {
	static let verifier = "dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk"
	static let state = "0123456789abcdef0123456789abcdef"
	let authorization = IntervalsAuthorization(verifier: verifier, state: state)

	@Test func challengeIsTheRFC7636S256OfTheVerifier() {
		#expect(
			IntervalsAuthorization.challenge(for: Self.verifier)
				== "E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM")
	}

	@Test func authorizationAsksClient1928ForTheMinimalScopeWithoutASecret() throws {
		let url = authorization.request.authorizationURL
		let components = try #require(URLComponents(url: url, resolvingAgainstBaseURL: false))
		#expect(components.scheme == "https")
		#expect(components.host == "intervals.icu")
		#expect(components.path == "/oauth/authorize")
		let items = Dictionary(
			(components.queryItems ?? []).map { ($0.name, $0.value) }, uniquingKeysWith: { $1 })
		#expect(
			items == [
				"client_id": "1928",
				"redirect_uri": "https://enduragent.icu/auth/intervals/callback",
				"scope": "ACTIVITY:READ,WELLNESS:READ,CALENDAR:WRITE,SETTINGS:READ",
				"state": Self.state,
				"code_challenge": "E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM",
				"code_challenge_method": "S256",
			])
		#expect(components.queryItems?.count == items.count)
		#expect(
			authorization.request.callbackURL.absoluteString
				== "https://enduragent.icu/auth/intervals/callback")
	}

	@Test func everySignInMakesAFreshUnguessableVerifierAndState() {
		let first = IntervalsAuthorization()
		let second = IntervalsAuthorization()
		#expect(first.verifier != second.verifier)
		#expect(first.state != second.state)
		let base64URL = Set("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_")
		#expect(first.verifier.count == 43)
		#expect(first.verifier.allSatisfy { base64URL.contains($0) })
		#expect(first.state.count == 32)
		#expect(first.state.allSatisfy { $0.isHexDigit })
	}

	static let callbacks: [(String, Result<String, IntervalsSignInFailure>)] = [
		("?code=granted&state=\(state)", .success("granted")),
		("?state=\(state)&code=a%2Fb%2Bc", .success("a/b+c")),
		("?code=granted&state=ffff", .failure(.rejected)),
		("?code=granted", .failure(.rejected)),
		("?code=&state=\(state)", .failure(.rejected)),
		("?code=one&code=two&state=\(state)", .failure(.rejected)),
		("?code=granted&state=\(state)&state=\(state)", .failure(.rejected)),
		("?error=access_denied&state=\(state)", .failure(.denied)),
		("?error=access_denied", .failure(.denied)),
		("?error=access_denied&state=ffff", .failure(.rejected)),
		("?error=server_error&state=\(state)", .failure(.rejected)),
	]

	@Test(arguments: callbacks)
	func callbackYieldsTheCodeOnlyForThisSignIn(
		query: String, expected: Result<String, IntervalsSignInFailure>
	) throws {
		let callback = try #require(
			URL(string: "https://enduragent.icu/auth/intervals/callback" + query))
		#expect(
			Result { () throws(IntervalsSignInFailure) in try authorization.code(from: callback) }
				== expected)
	}

	@Test(arguments: [
		"http://enduragent.icu/auth/intervals/callback",
		"https://evil.example/auth/intervals/callback",
		"https://enduragent.icu/auth/openrouter/callback",
		"https://enduragent.icu:8443/auth/intervals/callback",
		"https://someone@enduragent.icu/auth/intervals/callback",
		"enduragent://auth/intervals/callback",
	])
	func callbackFromAnyOtherAddressIsRejected(_ address: String) throws {
		let callback = try #require(URL(string: address + "?code=granted&state=\(Self.state)"))
		#expect(throws: IntervalsSignInFailure.rejected) {
			try authorization.code(from: callback)
		}
	}

	@Test func exchangeSendsThePublicClientFormAndReadsAnAnswerWithoutARefreshToken()
		async throws
	{
		let tokens = stubbedTokens { _ in
			(
				200,
				Data(
					#"{"token_type":"Bearer","access_token":"icu-access","scope":"ACTIVITY:READ","athlete":{"id":"2049151","name":"Ada"}}"#
						.utf8)
			)
		}
		let access = try await tokens.accessToken(code: "a/b+c d", verifier: Self.verifier)
		#expect(access == "icu-access")
		let request = try #require(IntervalsTokenStub.lastRequest)
		#expect(request.httpMethod == "POST")
		#expect(request.url?.absoluteString == "https://intervals.icu/api/oauth/token")
		#expect(
			request.value(forHTTPHeaderField: "Content-Type")
				== "application/x-www-form-urlencoded")
		let body = String(decoding: try #require(IntervalsTokenStub.lastBody), as: UTF8.self)
		#expect(body == "client_id=1928&code=a%2Fb%2Bc%20d&code_verifier=\(Self.verifier)")
		#expect(!body.contains("secret"))
	}

	static let answers: [(Int, String, IntervalsSignInFailure)] = [
		(400, #"{"error":"invalid_grant"}"#, .rejected),
		(401, "{}", .rejected),
		(403, "{}", .rejected),
		(503, "", .unreachable),
		(429, "", .unreachable),
		(200, "not json", .rejected),
		(200, #"{"token_type":"Bearer"}"#, .rejected),
		(200, #"{"token_type":"Bearer","access_token":""}"#, .rejected),
		(200, #"{"token_type":"Bearer","access_token":" icu-access "}"#, .rejected),
		(200, #"{"token_type":"mac","access_token":"icu-access"}"#, .rejected),
	]

	@Test(arguments: answers)
	func exchangeRefusesAnythingButABearerToken(
		status: Int, body: String, expected: IntervalsSignInFailure
	) async throws {
		let tokens = stubbedTokens(
			clock: FixedClock(now: "1998-06-13T08:00:00+02:00", timeZone: "UTC")
		) { _ in
			(status, Data(body.utf8))
		}
		await #expect(throws: expected) {
			_ = try await tokens.accessToken(code: "granted", verifier: Self.verifier)
		}
	}

	@Test func exchangeWithoutANetworkIsUnreachable() async throws {
		let tokens = stubbedTokens { _ in throw URLError(.notConnectedToInternet) }
		await #expect(throws: IntervalsSignInFailure.unreachable) {
			_ = try await tokens.accessToken(code: "granted", verifier: Self.verifier)
		}
	}

	@Test func exchangeInACanceledTaskIsCanceled() async throws {
		let tokens = stubbedTokens { _ in (200, Data(#"{"access_token":"icu-access"}"#.utf8)) }
		let exchange = Task {
			withUnsafeCurrentTask { $0?.cancel() }
			return try await tokens.accessToken(code: "granted", verifier: Self.verifier)
		}
		await #expect(throws: IntervalsSignInFailure.canceled) {
			_ = try await exchange.value
		}
		#expect(IntervalsTokenStub.lastRequest == nil)
	}

	@Test func disconnectRevokesTheTokenWithBearerAuthorization() async throws {
		let tokens = stubbedTokens { _ in (200, Data("{}".utf8)) }
		#expect(await tokens.revoke(access: "icu-access") == .revoked)
		let request = try #require(IntervalsTokenStub.lastRequest)
		#expect(request.httpMethod == "DELETE")
		#expect(request.url?.absoluteString == "https://intervals.icu/api/v1/disconnect-app")
		#expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer icu-access")
	}

	@Test(arguments: [
		(401, IntervalsRevocation.revoked), (403, .revoked), (500, .notConfirmed),
		(404, .notConfirmed),
	])
	func revocationAnswersSayWhetherTheTokenIsGone(status: Int, expected: IntervalsRevocation)
		async
	{
		let tokens = stubbedTokens { _ in (status, Data()) }
		#expect(await tokens.revoke(access: "icu-access") == expected)
	}

	@Test func revocationWithoutANetworkIsNotConfirmed() async {
		let tokens = stubbedTokens { _ in throw URLError(.notConnectedToInternet) }
		#expect(await tokens.revoke(access: "icu-access") == .notConfirmed)
	}

	private func stubbedTokens(
		clock: any Clock = SystemClock(), _ handler: @escaping IntervalsURLProtocolStub.Handler
	) -> IntervalsTokens {
		IntervalsTokenStub.reset()
		IntervalsTokenStub.handler = handler
		return IntervalsTokens(
			session: ephemeralSession(
				requestTimeout: 5, protocolClasses: [IntervalsTokenStub.self]),
			clock: clock)
	}
}
