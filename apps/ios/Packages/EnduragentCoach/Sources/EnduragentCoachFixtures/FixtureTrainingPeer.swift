import EnduragentCoach
import Foundation
import Synchronization

public final class FixtureTrainingPeer: Sendable {
	public enum Key: String, CaseIterable, Sendable {
		case athleteA
		case athleteB
		case rotatedA
		case rejected
		case unavailable

		public var secret: String {
			switch self {
			case .athleteA: NativeKeychainProof.syntheticKey
			case .athleteB: "other-athlete"
			case .rotatedA: "fixture-rotated-training-key"
			case .rejected: "fixture-rejected-training-key"
			case .unavailable: "fixture-unavailable-training-key"
			}
		}
	}

	private let secrets: any SecretStore
	public let signIn: FakeIntervalsSignIn
	public let athleteA: FakeIntervalsClient
	public let athleteB: FakeIntervalsClient
	private let rejected = FakeIntervalsClient(athleteName: "Unavailable", ftp: 0)
	private let unavailable = FakeIntervalsClient(athleteName: "Unavailable", ftp: 0)
	private let heldProfile = Mutex<FakeIntervalsReadGate?>(nil)

	public init(
		secrets: any SecretStore, athleteA: FakeIntervalsClient,
		signIn: FakeIntervalsSignIn = FakeIntervalsSignIn()
	) {
		self.secrets = secrets
		self.signIn = signIn
		self.athleteA = athleteA
		self.athleteB = FakeIntervalsClient(
			athlete: .cyclist(id: "i2002", name: "Bo Lind", ftp: 240))
		athleteB.wellness = [.on("1998-06-15", [.fitness: 35, .fatigue: 40])]
		rejected.fail(
			.profile,
			with: IntervalsError(code: "http", details: "Rejected fixture key", status: 401))
		unavailable.loseConnection(for: .profile)
	}

	public func client(for credential: IntervalsCredential) -> FakeIntervalsClient {
		switch credential {
		case .oauth(Key.athleteB.secret): athleteB
		case .oauth(Key.rejected.secret): rejected
		case .oauth(Key.unavailable.secret): unavailable
		default: athleteA
		}
	}

	public func replace(_ key: Key) throws {
		try secrets.storeIntervalsConnection(
			IntervalsConnection(
				id: ConnectionID(), credential: .oauth(access: key.secret), selection: .keyOwner,
				resolvedAthlete: nil))
	}

	public func delete() throws {
		try secrets.delete(.intervalsConnection)
	}

	public func holdNextProfile() {
		heldProfile.withLock { $0 = athleteA.hold(.profile) }
	}

	public func releaseProfile() async {
		let gate = heldProfile.withLock { held in
			defer { held = nil }
			return held
		}
		await gate?.release()
	}

	public func report() throws -> String {
		let current = try secrets.intervalsConnection()
		let key = Key.allCases.first { current?.credential == .oauth(access: $0.secret) }
		let receipt = Receipt(
			key: current == nil ? "deleted" : key?.rawValue ?? "athleteA",
			athleteAProfileReads: athleteA.count(of: .profile),
			athleteBProfileReads: athleteB.count(of: .profile),
			athleteAWrites: writes(athleteA), athleteBWrites: writes(athleteB),
			athleteACalendarCalls: calendarCalls(athleteA),
			athleteBCalendarCalls: calendarCalls(athleteB),
			signIns: signIn.requests.count,
			revoked: signIn.revoked.map { token in
				Key.allCases.first { $0.secret == token }?.rawValue ?? token
			})
		return String(decoding: try JSONEncoder().encode(receipt), as: UTF8.self)
	}

	private func writes(_ client: FakeIntervalsClient) -> Int {
		client.calls.filter {
			switch $0 {
			case .createEvent, .updateEvent, .deleteEvent: true
			default: false
			}
		}.count
	}

	private func calendarCalls(_ client: FakeIntervalsClient) -> Int {
		client.calls.filter(\.isCalendarCall).count
	}

	private struct Receipt: Encodable {
		let key: String
		let athleteAProfileReads: Int
		let athleteBProfileReads: Int
		let athleteAWrites: Int
		let athleteBWrites: Int
		let athleteACalendarCalls: Int
		let athleteBCalendarCalls: Int
		let signIns: Int
		let revoked: [String]
	}
}
