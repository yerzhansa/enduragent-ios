#if DEBUG
	import EnduragentCoach
	import EnduragentCoachFixtures
	import Foundation

	enum FixtureHostPolicy: Equatable {
		case immediate
		case backgroundTime
		case expireAfter(Duration)

		var expiry: Duration? {
			guard case .expireAfter(let duration) = self else { return nil }
			return duration
		}

		init(argument raw: String) throws {
			if raw == "background-time" {
				self = .backgroundTime
				return
			}
			let words = raw.split(separator: " ")
			guard words.count == 2, words[0] == "expire-after", let seconds = Int(words[1]),
				seconds > 0
			else {
				throw FixtureLaunchError.unknownArgument(
					key: FixtureLaunch.hostArgumentKey, value: raw)
			}
			self = .expireAfter(.seconds(seconds))
		}
	}

	enum FixtureRecoveryPolicy: String {
		case readable
		case unreadable
	}

	enum FixtureLaunchError: Error {
		case nativeProofBuildRequired
		case unknownFixture(String)
		case unknownArgument(key: String, value: String)
		case defaultsSuiteUnavailable(String)
		case upgradeStoreMissing(String)
	}

	extension FixtureErasure {
		var result: Result<Void, any Error> {
			switch self {
			case .erased, .iCloudLater, .exportHeld: .success(())
			case .unreachable: .failure(URLError(.notConnectedToInternet))
			case .refused, .refusedICloudLater: .failure(CreditsFailure.unauthorized)
			case .rateLimited: .failure(CreditsFailure.rateLimited)
			}
		}

		var export: FixtureExport {
			switch self {
			case .erased, .unreachable, .refused, .rateLimited: .confirmed
			case .iCloudLater, .refusedICloudLater: .noAccount
			case .exportHeld: .held
			}
		}
	}

	struct FixtureLaunch {
		static let nameArgumentKey = "EnduragentFixture"
		static let storeArgumentKey = "EnduragentFixtureStore"
		static let keychainArgumentKey = "EnduragentFixtureKeychain"
		static let coalescingArgumentKey = "EnduragentFixtureCoalescing"
		static let recoveryArgumentKey = "EnduragentFixtureRecovery"
		static let hostArgumentKey = "EnduragentFixtureHost"
		static let resetArgumentKey = "EnduragentFixtureReset"
		static let clockArgumentKey = "EnduragentFixtureClock"
		static let calendarSaveArgumentKey = "EnduragentFixtureCalendarSave"
		static let calendarReadArgumentKey = "EnduragentFixtureCalendarRead"
		static let recordReadArgumentKey = "EnduragentFixtureRecordRead"
		static let presentationArgumentKey = "EnduragentFixturePresentation"
		static let reviewStageArgumentKey = "EnduragentFixtureReviewStage"
		static let planSaveArgumentKey = "EnduragentFixturePlanSave"
		static let planTapArgumentKey = "EnduragentFixturePlanTap"
		static let replyParserArgumentKey = "EnduragentFixtureReplyParser"
		static let trainingDisplayArgumentKey = "EnduragentFixtureTrainingDisplay"
		static let credentialWriteArgumentKey = "EnduragentFixtureCredentialWrite"
		static let accessArgumentKey = "EnduragentFixtureAccess"
		static let catalogArgumentKey = "EnduragentFixtureCatalog"
		static let creditsArgumentKey = "EnduragentFixtureCredits"
		static let signInArgumentKey = "EnduragentFixtureSignIn"
		static let revocationArgumentKey = "EnduragentFixtureRevocation"
		static let feedbackArgumentKey = "EnduragentFixtureFeedback"
		static let journalArgumentKey = "EnduragentFixtureJournal"
		static let erasureArgumentKey = "EnduragentFixtureErasure"
		static let purchaseArgumentKey = "EnduragentFixturePurchase"
		static let defaultClock = "1998-06-15T08:00:00Z"
		static let timeZone = "Europe/Ljubljana"
		static let firstWeekName = "first-week"
		static let defaultsSuiteName = "icu.enduragent.fixture"
		static let directoryName = "fixture"

		var name: String
		var store: FixtureStorePolicy
		var keychain: FixtureKeychainPolicy
		var directory: URL
		var defaultsSuiteName: String
		var coalescing = CoalescingPolicy.npm
		var recovery = FixtureRecoveryPolicy.readable
		var host = FixtureHostPolicy.immediate
		var clock = FixtureLaunch.defaultClock
		var calendarSaveFault: FixtureCalendarSaveFault?
		var calendarReadFault: FixtureCalendarReadFault?
		var recordReadFault: FixtureRecordReadFault?
		var presentationFault: FixturePresentationFault?
		var reviewStage: FixtureReviewStage?
		var planSaveStage: FixturePlanSaveStage?
		var planTap: FixturePlanTap?
		var resetFault: FixtureResetFault?
		var replyParserFault: FixtureReplyParserFault?
		var trainingDisplay: FixtureTrainingDisplay?
		var credentialWriteFault: FixtureCredentialWriteFault?
		var accessMethod = FixtureAccessMethod.credits
		var creditsOutcome = FixtureCreditsOutcome.ready
		var signIn = FixtureSignInOutcome.athleteA
		var revocation = FakeIntervalsSignIn.Revocation.answers
		var catalogResponse = FixtureCatalogResponse.offline
		var feedback: FixtureFeedbackScript?
		var journal = FixtureJournal.saving
		var erasure = FixtureErasure.erased
		var purchase = FixturePurchaseOutcome.added

		static func fromArguments(_ arguments: UserDefaults = .standard) throws -> FixtureLaunch? {
			guard let name = arguments.string(forKey: nameArgumentKey) else { return nil }
			return FixtureLaunch(
				name: name,
				store: try policy(arguments, key: storeArgumentKey) ?? .fresh,
				keychain: try policy(arguments, key: keychainArgumentKey) ?? .unlocked,
				directory: try applicationSupportDirectory(),
				defaultsSuiteName: defaultsSuiteName,
				coalescing: try coalescing(arguments) ?? .npm,
				recovery: try policy(arguments, key: recoveryArgumentKey) ?? .readable,
				host: try arguments.string(forKey: hostArgumentKey).map(FixtureHostPolicy.init)
					?? .immediate,
				clock: try clock(arguments) ?? defaultClock,
				calendarSaveFault: try policy(arguments, key: calendarSaveArgumentKey),
				calendarReadFault: try policy(arguments, key: calendarReadArgumentKey),
				recordReadFault: try policy(arguments, key: recordReadArgumentKey),
				presentationFault: try policy(arguments, key: presentationArgumentKey),
				reviewStage: try policy(arguments, key: reviewStageArgumentKey),
				planSaveStage: try policy(arguments, key: planSaveArgumentKey),
				planTap: try policy(arguments, key: planTapArgumentKey),
				resetFault: try policy(arguments, key: resetArgumentKey),
				replyParserFault: try policy(arguments, key: replyParserArgumentKey),
				trainingDisplay: try policy(arguments, key: trainingDisplayArgumentKey),
				credentialWriteFault: try policy(arguments, key: credentialWriteArgumentKey),
				accessMethod: try policy(arguments, key: accessArgumentKey) ?? .credits,
				creditsOutcome: try policy(arguments, key: creditsArgumentKey) ?? .ready,
				signIn: try policy(arguments, key: signInArgumentKey) ?? .athleteA,
				revocation: try policy(arguments, key: revocationArgumentKey) ?? .answers,
				catalogResponse: try policy(arguments, key: catalogArgumentKey) ?? .offline,
				feedback: try policy(arguments, key: feedbackArgumentKey),
				journal: try policy(arguments, key: journalArgumentKey) ?? .saving,
				erasure: try policy(arguments, key: erasureArgumentKey) ?? .erased,
				purchase: try policy(arguments, key: purchaseArgumentKey) ?? .added
			)
		}

		static func firstWeek() throws -> FixtureLaunch {
			FixtureLaunch(
				name: firstWeekName,
				store: .fresh,
				keychain: .unlocked,
				directory: try applicationSupportDirectory(),
				defaultsSuiteName: defaultsSuiteName
			)
		}

		@MainActor
		func prepare() throws -> UserDefaults {
			guard let defaults = UserDefaults(suiteName: defaultsSuiteName) else {
				throw FixtureLaunchError.defaultsSuiteUnavailable(defaultsSuiteName)
			}
			let files = FileManager.default
			if store != .keep {
				defaults.removePersistentDomain(forName: defaultsSuiteName)
				if files.fileExists(atPath: directory.path) {
					try files.removeItem(at: directory)
				}
			}
			try files.createDirectory(at: directory, withIntermediateDirectories: true)
			if let resource = store.upgradeResource {
				guard
					let source = Bundle.main.url(
						forResource: resource.name, withExtension: nil,
						subdirectory: resource.folder)
				else { throw FixtureLaunchError.upgradeStoreMissing(resource.name) }
				for name in ["synced-records.store", "local-records.store"] {
					try files.copyItem(
						at: source.appending(path: name), to: directory.appending(path: name))
				}
				if store == .preVault {
					try Data(#"{"intervalsApiKey":"fixture-pre-vault-key"}"#.utf8).write(
						to: directory.appending(path: "secrets.json"), options: .atomic)
				}
				defaults.set(resource.device, forKey: AppServices.deviceDefaultsKey)
				defaults.set(true, forKey: ShellModel.onboardingCompletedKey)
			}

			return defaults
		}

		private static func policy<Policy: RawRepresentable>(
			_ arguments: UserDefaults, key: String
		) throws -> Policy? where Policy.RawValue == String {
			guard let raw = arguments.string(forKey: key) else { return nil }
			guard let policy = Policy(rawValue: raw) else {
				throw FixtureLaunchError.unknownArgument(key: key, value: raw)
			}
			return policy
		}

		private static func coalescing(_ arguments: UserDefaults) throws -> CoalescingPolicy? {
			guard let raw = arguments.string(forKey: coalescingArgumentKey) else { return nil }
			guard let milliseconds = Int(raw), milliseconds > 0 else {
				throw FixtureLaunchError.unknownArgument(key: coalescingArgumentKey, value: raw)
			}
			return CoalescingPolicy(window: .milliseconds(milliseconds))
		}

		private static func clock(_ arguments: UserDefaults) throws -> String? {
			guard let raw = arguments.string(forKey: clockArgumentKey) else { return nil }
			let formatter = ISO8601DateFormatter()
			formatter.formatOptions = [.withInternetDateTime, .withColonSeparatorInTimeZone]
			guard formatter.date(from: raw) != nil else {
				throw FixtureLaunchError.unknownArgument(key: clockArgumentKey, value: raw)
			}
			return raw
		}

		func afterErasure() -> FixtureLaunch {
			var kept = self
			kept.store = .keep
			return kept
		}

		private static func applicationSupportDirectory() throws -> URL {
			let root = try FileManager.default.url(
				for: .applicationSupportDirectory,
				in: .userDomainMask,
				appropriateFor: nil,
				create: true
			)
			return root.appending(path: directoryName, directoryHint: .isDirectory)
		}
	}
#endif
