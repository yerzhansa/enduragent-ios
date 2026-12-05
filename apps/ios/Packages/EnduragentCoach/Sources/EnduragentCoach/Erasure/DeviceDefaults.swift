import Foundation

public enum CreditsRecordFate: String, Sendable, Equatable {
	case erased
	case kept
}

package struct LocalErasure: Sendable, Equatable {
	var credits: CreditsRecordFate
}

package enum ErasureProgress: Sendable, Equatable {
	case askingCredits
	case erasingLocally(LocalErasure)
}

public struct ErasureRun: Sendable, Equatable {
	let progress: ErasureProgress
	let began: Date
	let device: DeviceDefaults
}

public struct DeviceDefaults: Sendable, Equatable {
	private static let namespace = "enduragent."
	private static let erasureKey = "enduragent.erasure"
	private let suiteName: String?

	public init(suiteName: String?) {
		self.suiteName = suiteName
	}

	private var defaults: UserDefaults {
		guard let defaults = UserDefaults(suiteName: suiteName) else {
			preconditionFailure("The defaults suite \(suiteName ?? "standard") cannot be opened")
		}
		return defaults
	}

	private var storedErasure: StoredErasure? {
		defaults.dictionary(forKey: Self.erasureKey).flatMap { StoredErasure(stored: $0, on: self) }
	}

	public var erasureRun: ErasureRun? {
		guard case .resumable(let run)? = storedErasure else { return nil }
		return run
	}

	var unsweptRecordCutoff: Date? {
		guard case .unsweptRecords(let began)? = storedErasure else { return nil }
		return began
	}

	func dropUnresumableErasure() {
		guard defaults.object(forKey: Self.erasureKey) != nil, storedErasure == nil else { return }
		defaults.removeObject(forKey: Self.erasureKey)
	}

	func mark(_ run: ErasureRun) {
		defaults.set(run.stored, forKey: Self.erasureKey)
	}

	func unmark() {
		defaults.removeObject(forKey: Self.erasureKey)
	}

	func erase() {
		for key in defaults.dictionaryRepresentation().keys where key.hasPrefix(Self.namespace) {
			defaults.removeObject(forKey: key)
		}
	}
}

enum StoredErasure {
	case resumable(ErasureRun)
	case unsweptRecords(before: Date)

	init?(stored: [String: Any], on device: DeviceDefaults) {
		guard let began = stored[ErasureField.began] as? Date,
			let step = (stored[ErasureField.step] as? String).flatMap(
				ErasureStoredStep.init(rawValue:))
		else { return nil }
		switch step {
		case .askingCredits:
			self = .resumable(ErasureRun(progress: .askingCredits, began: began, device: device))
		case .erasingLocally:
			guard
				let credits = (stored[ErasureField.credits] as? String).flatMap(
					CreditsRecordFate.init(rawValue:))
			else { return nil }
			self = .resumable(
				ErasureRun(
					progress: .erasingLocally(LocalErasure(credits: credits)), began: began,
					device: device))
		case .iCloudPending:
			self = .unsweptRecords(before: began)
		}
	}
}

private enum ErasureField {
	static let step = "step"
	static let credits = "credits"
	static let began = "began"
}

private enum ErasureStoredStep: String {
	case askingCredits
	case erasingLocally
	case iCloudPending
}

extension ErasureRun {
	var stored: [String: Any] {
		switch progress {
		case .askingCredits:
			[
				ErasureField.step: ErasureStoredStep.askingCredits.rawValue,
				ErasureField.began: began,
			]
		case .erasingLocally(let local):
			[
				ErasureField.step: ErasureStoredStep.erasingLocally.rawValue,
				ErasureField.began: began,
				ErasureField.credits: local.credits.rawValue,
			]
		}
	}
}
