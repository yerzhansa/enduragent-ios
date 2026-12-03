import CryptoKit
import Foundation

public protocol IntervalsAuthorizer: Sendable {
	func authorize(_ request: IntervalsAuthRequest) async throws(IntervalsSignInFailure) -> URL
}

public struct IntervalsAuthRequest: Sendable, Equatable {
	public let authorizationURL: URL
	public let callbackURL: URL
}

public enum IntervalsSignInFailure: Error, Sendable, Equatable {
	case canceled
	case presentationUnavailable
	case denied
	case rejected
	case unreachable
}

public enum IntervalsRevocation: Sendable, Equatable {
	case revoked
	case notConfirmed
	case keyRemoved
}

public struct IntervalsSignInService: Sendable {
	package let authorizer: any IntervalsAuthorizer
	package let tokens: IntervalsTokens

	public init(authorizer: any IntervalsAuthorizer) {
		self.init(authorizer: authorizer, tokens: IntervalsTokens())
	}

	package init(authorizer: any IntervalsAuthorizer, tokens: IntervalsTokens) {
		self.authorizer = authorizer
		self.tokens = tokens
	}
}

package enum IntervalsSignInPolicy {
	package static let clientID = "1928"
	package static let scope = "ACTIVITY:READ,WELLNESS:READ,CALENDAR:WRITE,SETTINGS:READ"
	package static let exchangeTimeout: TimeInterval = 15
	package static let authorizationURL = url("https://intervals.icu/oauth/authorize")
	package static let tokenURL = url("https://intervals.icu/api/oauth/token")
	package static let callbackURL = url("https://enduragent.icu/auth/intervals/callback")

	private static func url(_ raw: String) -> URL {
		guard let url = URL(string: raw) else { fatalError("\(raw) is invalid") }
		return url
	}
}

package struct IntervalsAuthorization: Sendable {
	package let verifier: String
	package let state: String
	package let request: IntervalsAuthRequest

	package init() {
		self.init(
			verifier: Self.randomBase64URL(byteCount: 32), state: Self.randomHex(byteCount: 16))
	}

	package init(verifier: String, state: String) {
		self.verifier = verifier
		self.state = state
		guard
			var authorization = URLComponents(
				url: IntervalsSignInPolicy.authorizationURL, resolvingAgainstBaseURL: false)
		else { fatalError("The intervals.icu authorization URL is invalid") }
		authorization.queryItems = [
			URLQueryItem(name: "client_id", value: IntervalsSignInPolicy.clientID),
			URLQueryItem(
				name: "redirect_uri", value: IntervalsSignInPolicy.callbackURL.absoluteString),
			URLQueryItem(name: "scope", value: IntervalsSignInPolicy.scope),
			URLQueryItem(name: "state", value: state),
			URLQueryItem(name: "code_challenge", value: Self.challenge(for: verifier)),
			URLQueryItem(name: "code_challenge_method", value: "S256"),
		]
		guard let url = authorization.url else {
			fatalError("The intervals.icu authorization request is invalid")
		}
		self.request = IntervalsAuthRequest(
			authorizationURL: url, callbackURL: IntervalsSignInPolicy.callbackURL)
	}

	package static func challenge(for verifier: String) -> String {
		base64URL(Data(SHA256.hash(data: Data(verifier.utf8))))
	}

	package func code(from callback: URL) throws(IntervalsSignInFailure) -> String {
		let expected = IntervalsSignInPolicy.callbackURL
		guard let components = URLComponents(url: callback, resolvingAgainstBaseURL: false),
			components.scheme == expected.scheme, components.host == expected.host,
			components.percentEncodedPath == expected.path,
			components.port == nil || components.port == 443,
			components.user == nil, components.password == nil
		else { throw .rejected }
		let items = components.queryItems ?? []
		func only(_ name: String) throws(IntervalsSignInFailure) -> String? {
			let values = items.filter { $0.name == name }
			guard values.count <= 1 else { throw .rejected }
			return values.first?.value
		}
		let returnedState = try only("state")
		if let error = try only("error") {
			guard returnedState == nil || returnedState == state else { throw .rejected }
			throw error == "access_denied" ? .denied : .rejected
		}
		guard returnedState == state, let code = try only("code"), !code.isEmpty else {
			throw .rejected
		}
		return code
	}

	private static func randomBase64URL(byteCount: Int) -> String {
		base64URL(Data(randomBytes(byteCount)))
	}

	private static func randomHex(byteCount: Int) -> String {
		randomBytes(byteCount).map { String(format: "%02x", $0) }.joined()
	}

	private static func randomBytes(_ count: Int) -> [UInt8] {
		var generator = SystemRandomNumberGenerator()
		return (0..<count).map { _ in UInt8.random(in: .min ... .max, using: &generator) }
	}

	private static func base64URL(_ data: Data) -> String {
		data.base64EncodedString()
			.replacingOccurrences(of: "+", with: "-")
			.replacingOccurrences(of: "/", with: "_")
			.replacingOccurrences(of: "=", with: "")
	}
}

package struct IntervalsTokens: Sendable {
	private let session: URLSession
	private let clock: any Clock

	package init(
		session: URLSession = ephemeralSession(
			requestTimeout: IntervalsSignInPolicy.exchangeTimeout,
			resourceTimeout: IntervalsSignInPolicy.exchangeTimeout),
		clock: any Clock = SystemClock()
	) {
		self.session = session
		self.clock = clock
	}

	package func revoke(access: String) async -> IntervalsRevocation {
		await IntervalsRESTClient(
			credential: .oauth(access: access), session: session, clock: clock
		)
		.disconnectApp()
	}

	package func accessToken(code: String, verifier: String) async throws(IntervalsSignInFailure)
		-> String
	{
		var request = URLRequest(url: IntervalsSignInPolicy.tokenURL)
		request.httpMethod = "POST"
		request.timeoutInterval = IntervalsSignInPolicy.exchangeTimeout
		request.setValue(
			"application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
		request.setValue("application/json", forHTTPHeaderField: "Accept")
		request.httpBody = Data(
			Self.form([
				("client_id", IntervalsSignInPolicy.clientID), ("code", code),
				("code_verifier", verifier),
			]).utf8)
		let data: Data
		let response: HTTPURLResponse
		do {
			(data, response) = try await IntervalsTransport(session: session, clock: clock)
				.send(request)
		} catch is CancellationError {
			throw .canceled
		} catch let error as URLError where error.code == .cancelled {
			throw .canceled
		} catch {
			throw .unreachable
		}
		guard (200..<300).contains(response.statusCode) else {
			throw response.statusCode >= 500 || response.statusCode == 429
				? .unreachable : .rejected
		}
		let answer: TokenAnswer
		do {
			answer = try JSONDecoder().decode(TokenAnswer.self, from: data)
		} catch {
			throw .rejected
		}
		guard !answer.accessToken.isEmpty,
			answer.accessToken.trimmingCharacters(in: .whitespacesAndNewlines)
				== answer.accessToken,
			answer.tokenType.map({ $0.lowercased() == "bearer" }) ?? true
		else { throw .rejected }
		return answer.accessToken
	}

	private static let unreserved = Set(
		"ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~".utf8)

	private static func form(_ fields: [(String, String)]) -> String {
		fields.map { name, value in "\(name)=\(encoded(value))" }.joined(separator: "&")
	}

	private static func encoded(_ value: String) -> String {
		value.utf8.map { byte in
			unreserved.contains(byte)
				? String(UnicodeScalar(byte)) : String(format: "%%%02X", byte)
		}.joined()
	}

	private struct TokenAnswer: Decodable {
		let accessToken: String
		let tokenType: String?

		enum CodingKeys: String, CodingKey {
			case accessToken = "access_token"
			case tokenType = "token_type"
		}
	}
}
