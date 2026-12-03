import AuthenticationServices
import EnduragentCoachFixtures
import Testing
import UIKit

@testable import Enduragent
@testable import EnduragentCoach

@MainActor
@Suite(.timeLimit(.minutes(1)))
struct IntervalsSignInSessionTests {
	@Test func authorizationStartsOneHTTPSSystemSessionAndReturnsTheFirstCallback() async throws {
		let harness = try SignInHarness()
		let first = harness.callback(code: "synthetic")
		let result = try await harness.run { _ in
			let session = harness.session
			#expect(session.starts == 1)
			#expect(session.url == harness.request.authorizationURL)
			let callback = try #require(session.callback)
			#expect(callback.matchesURL(harness.request.callbackURL))
			for address in [
				"enduragent://auth/intervals/callback",
				"https://other.example/auth/intervals/callback",
				"https://enduragent.icu/auth/openrouter/callback",
			] {
				#expect(!callback.matchesURL(try #require(URL(string: address))))
			}
			let provider = try #require(session.presentationContextProvider)
			let native = ASWebAuthenticationSession(
				url: harness.request.authorizationURL, callback: callback
			) { _, _ in }
			#expect(provider.presentationAnchor(for: native) === harness.anchor)
			session.complete(first)
			session.complete(harness.callback(code: "late"))
		}
		#expect(result == .success(first))
		#expect(harness.session.starts == 1)
	}

	@Test(arguments: ["anchor", "start", "context-missing", "context-invalid", "other-error"])
	func presentationRefusalReturnsUnavailable(fault: String) async throws {
		let harness = try SignInHarness(hasAnchor: fault != "anchor")
		harness.session.startsSuccessfully = fault != "start"
		let result: Result<URL, IntervalsSignInFailure>
		if !["anchor", "start"].contains(fault) {
			result = try await harness.run { _ in
				let code =
					fault == "context-missing"
					? ASWebAuthenticationSessionError.Code.presentationContextNotProvided.rawValue
					: fault == "other-error"
						? ASWebAuthenticationSessionError.Code.canceledLogin.rawValue
						: ASWebAuthenticationSessionError.Code.presentationContextInvalid.rawValue
				harness.session.complete(
					nil,
					error: NSError(
						domain: fault == "other-error"
							? "synthetic" : ASWebAuthenticationSessionError.errorDomain,
						code: code))
			}
		} else {
			result = try await harness.run()
		}
		#expect(result == .failure(.presentationUnavailable))
		#expect(harness.session.starts == (fault == "anchor" ? 0 : 1))
		#expect(harness.creations == (fault == "anchor" ? 0 : 1))
	}

	@Test func systemCancellationReturnsTypedCanceled() async throws {
		let harness = try SignInHarness()
		let result = try await harness.run { _ in
			harness.session.complete(
				harness.callback(code: "ignored"),
				error: NSError(
					domain: ASWebAuthenticationSessionError.errorDomain,
					code: ASWebAuthenticationSessionError.Code.canceledLogin.rawValue))
		}
		#expect(result == .failure(.canceled))
	}

	@Test func aSessionThatEndsWithoutACallbackIsRejected() async throws {
		let harness = try SignInHarness()
		let result = try await harness.run { _ in harness.session.complete(nil) }
		#expect(result == .failure(.rejected))
	}

	@Test func taskCancellationDismissesTheHeldSession() async throws {
		let harness = try SignInHarness()
		let result = try await harness.run { operation in operation.cancel() }
		#expect(result == .failure(.canceled))
		#expect(harness.session.cancels == 1)
	}
}

@MainActor
private final class SignInHarness {
	let request = IntervalsAuthorization().request
	let anchor: UIWindow?
	let session = ControlledWebAuthenticationSession()
	private(set) var creations = 0
	private var authorizer: IntervalsSignInSession {
		IntervalsSignInSession(
			presentationAnchor: { self.anchor },
			makeSession: { url, callback, completion in
				self.creations += 1
				self.session.url = url
				self.session.callback = callback
				self.session.completion = completion
				return self.session
			})
	}

	func callback(code: String) -> URL {
		request.callbackURL.appending(queryItems: [URLQueryItem(name: "code", value: code)])
	}

	init(hasAnchor: Bool = true) throws {
		if hasAnchor {
			let scene = try #require(
				UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
			anchor = UIWindow(windowScene: scene)
		} else {
			anchor = nil
		}
	}

	func run(
		whenStarted: ((Task<Result<URL, IntervalsSignInFailure>, Never>) throws -> Void)? = nil
	) async throws -> Result<URL, IntervalsSignInFailure> {
		let adapter = authorizer
		let request = request
		let operation = Task {
			do throws(IntervalsSignInFailure) {
				return Result<URL, IntervalsSignInFailure>.success(
					try await adapter.authorize(request))
			} catch { return .failure(error) }
		}
		return try await withThrowingTaskGroup(of: Result<URL, IntervalsSignInFailure>?.self) {
			group in
			defer {
				operation.cancel()
				group.cancelAll()
			}
			group.addTask { await operation.value }
			group.addTask {
				try await Task.sleep(for: TestWaitLimit.hangGuard.duration)
				return nil
			}
			if let whenStarted {
				let deadline = ContinuousClock.now + TestWaitLimit.hangGuard.duration
				while session.starts == 0, ContinuousClock.now < deadline {
					try await Task.sleep(for: .milliseconds(10))
				}
				try #require(session.starts == 1)
				try whenStarted(operation)
			}
			return try #require(
				try await group.next() ?? nil, "Authorization exceeded the test deadline")
		}
	}
}

@MainActor
private final class ControlledWebAuthenticationSession: WebAuthenticationSession {
	weak var presentationContextProvider: (any ASWebAuthenticationPresentationContextProviding)?
	var url: URL?
	var callback: ASWebAuthenticationSession.Callback?
	var completion: ASWebAuthenticationSession.CompletionHandler?
	var startsSuccessfully = true
	private(set) var starts = 0
	private(set) var cancels = 0

	func start() -> Bool {
		starts += 1
		return startsSuccessfully
	}

	func cancel() { cancels += 1 }

	func complete(_ url: URL?, error: (any Error)? = nil) { completion?(url, error) }
}
