import CryptoKit
import EnduragentCoach
import Foundation
import Synchronization

public final class FakeIntervalsSignIn: Sendable {
	public enum Outcome: Sendable, Equatable {
		case grants(access: String)
		case denied
		case canceled
		case unreachable
		case forgedState
	}

	public enum Revocation: String, Sendable, CaseIterable {
		case answers
		case offline
	}

	package static let unreachableCode = "unreachable"
	private static let fakeHeader = "X-Enduragent-Fixture-Sign-In"
	private static let fakes = Mutex<[String: FakeIntervalsSignIn]>([:])

	private struct Grant: Sendable {
		let access: String
		let challenge: String
	}

	private struct State: Sendable {
		var next: Outcome
		var revocation: Revocation
		var requests: [IntervalsAuthRequest] = []
		var grants: [String: Grant] = [:]
		var exchangedCodes: [String] = []
		var revoked: [String] = []
	}

	private let id = UUID().uuidString
	private let state: Mutex<State>

	public init(
		next: Outcome = .grants(access: FixtureTrainingPeer.Key.athleteA.secret),
		revocation: Revocation = .answers
	) {
		state = Mutex(State(next: next, revocation: revocation))
		Self.fakes.withLock { $0[id] = self }
	}

	public var next: Outcome {
		get { state.withLock { $0.next } }
		set { state.withLock { $0.next = newValue } }
	}

	public var revocation: Revocation {
		get { state.withLock { $0.revocation } }
		set { state.withLock { $0.revocation = newValue } }
	}

	public var requests: [IntervalsAuthRequest] { state.withLock { $0.requests } }
	public var exchangedCodes: [String] { state.withLock { $0.exchangedCodes } }
	public var revoked: [String] { state.withLock { $0.revoked } }

	public func service(clock: any Clock = SystemClock()) -> IntervalsSignInService {
		IntervalsSignInService(
			authorizer: FakeIntervalsAuthorizer(fake: self),
			tokens: IntervalsTokens(
				session: ephemeralSession(
					requestTimeout: IntervalsSignInPolicy.exchangeTimeout,
					protocolClasses: [FakeIntervalsSignInProtocol.self],
					headers: [Self.fakeHeader: id]),
				clock: clock))
	}

	fileprivate func authorizing(_ request: IntervalsAuthRequest) -> (Outcome, code: String) {
		let challenge = Self.query(request.authorizationURL, "code_challenge") ?? ""
		return state.withLock { state in
			state.requests.append(request)
			let code = "fixture-code-\(state.requests.count)"
			if case .grants(let access) = state.next {
				state.grants[code] = Grant(access: access, challenge: challenge)
			}
			return (state.next, code)
		}
	}

	fileprivate static func query(_ url: URL, _ name: String) -> String? {
		URLComponents(url: url, resolvingAgainstBaseURL: false)?
			.queryItems?.first { $0.name == name }?.value
	}

	fileprivate static func answer(_ request: URLRequest) throws -> (Int, Data) {
		guard let id = request.value(forHTTPHeaderField: fakeHeader),
			let fake = fakes.withLock({ $0[id] })
		else { throw URLError(.badServerResponse) }
		switch (request.httpMethod, request.url?.absoluteString) {
		case ("POST", "https://intervals.icu/api/oauth/token"):
			return fake.exchange(httpBody(from: request) ?? Data())
		case ("DELETE", "https://intervals.icu/api/v1/disconnect-app"):
			return try fake.disconnect(request.value(forHTTPHeaderField: "Authorization"))
		default:
			return (404, Data())
		}
	}

	private func exchange(_ body: Data) -> (Int, Data) {
		let form = URLComponents(string: "?" + String(decoding: body, as: UTF8.self))?.queryItems
		let field = { (name: String) in form?.first { $0.name == name }?.value ?? "" }
		let code = field("code")
		let grant = state.withLock { state in
			state.exchangedCodes.append(code)
			return state.grants.removeValue(forKey: code)
		}
		if code == Self.unreachableCode { return (503, Data()) }
		guard let grant, field("client_id") == IntervalsSignInPolicy.clientID,
			Self.challenge(for: field("code_verifier")) == grant.challenge
		else { return (400, Data(#"{"error":"invalid_grant"}"#.utf8)) }
		let token: JSONValue = .object([
			"token_type": .string("Bearer"), "access_token": .string(grant.access),
			"scope": .string(IntervalsSignInPolicy.scope),
			"athlete": .object(["id": .string("1001"), "name": .string("Fixture")]),
		])
		return (200, Data(token.canonicalDigestInput().utf8))
	}

	private static func challenge(for verifier: String) -> String {
		Data(SHA256.hash(data: Data(verifier.utf8))).base64EncodedString()
			.replacingOccurrences(of: "+", with: "-")
			.replacingOccurrences(of: "/", with: "_")
			.replacingOccurrences(of: "=", with: "")
	}

	private func disconnect(_ authorization: String?) throws -> (Int, Data) {
		let token = authorization.map { String($0.dropFirst("Bearer ".count)) } ?? ""
		return try state.withLock { state in
			guard state.revocation == .answers else { throw URLError(.notConnectedToInternet) }
			state.revoked.append(token)
			return (200, Data("{}".utf8))
		}
	}
}

private struct FakeIntervalsAuthorizer: IntervalsAuthorizer {
	let fake: FakeIntervalsSignIn

	func authorize(_ request: IntervalsAuthRequest) async throws(IntervalsSignInFailure) -> URL {
		let (outcome, code) = fake.authorizing(request)
		let state = FakeIntervalsSignIn.query(request.authorizationURL, "state")
		var callback = URLComponents(url: request.callbackURL, resolvingAgainstBaseURL: false)
		switch outcome {
		case .canceled:
			throw .canceled
		case .denied:
			callback?.queryItems = [
				URLQueryItem(name: "error", value: "access_denied"),
				URLQueryItem(name: "state", value: state),
			]
		case .grants:
			callback?.queryItems = [
				URLQueryItem(name: "code", value: code),
				URLQueryItem(name: "state", value: state),
			]
		case .forgedState:
			callback?.queryItems = [
				URLQueryItem(name: "code", value: code),
				URLQueryItem(name: "state", value: "forged-state"),
			]
		case .unreachable:
			callback?.queryItems = [
				URLQueryItem(name: "code", value: FakeIntervalsSignIn.unreachableCode),
				URLQueryItem(name: "state", value: state),
			]
		}
		guard let url = callback?.url else { throw .rejected }
		return url
	}
}

private final class FakeIntervalsSignInProtocol: URLProtocol, @unchecked Sendable {
	override class func canInit(with request: URLRequest) -> Bool { true }

	override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

	override func startLoading() {
		do {
			let (status, data) = try FakeIntervalsSignIn.answer(request)
			guard let url = request.url,
				let response = HTTPURLResponse(
					url: url, statusCode: status, httpVersion: "HTTP/1.1",
					headerFields: ["Content-Type": "application/json"])
			else { throw URLError(.badURL) }
			client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
			client?.urlProtocol(self, didLoad: data)
			client?.urlProtocolDidFinishLoading(self)
		} catch {
			client?.urlProtocol(self, didFailWithError: error)
		}
	}

	override func stopLoading() {}
}
