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

	public var erasureRun: ErasureRun? {
		defaults.dictionary(forKey: Self.erasureKey).flatMap { ErasureRun(stored: $0, on: self) }
	}

	public func dropUnresumableErasure() {
		guard defaults.object(forKey: Self.erasureKey) != nil, erasureRun == nil else { return }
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

extension ErasureRun {
	private enum Field {
		static let step = "step"
		static let credits = "credits"
		static let began = "began"
	}

	private enum Step: String {
		case askingCredits
		case erasingLocally
	}

	init?(stored: [String: Any], on device: DeviceDefaults) {
		guard let began = stored[Field.began] as? Date,
			let step = (stored[Field.step] as? String).flatMap(Step.init(rawValue:))
		else { return nil }
		switch step {
		case .askingCredits:
			self.init(progress: .askingCredits, began: began, device: device)
		case .erasingLocally:
			guard
				let credits = (stored[Field.credits] as? String).flatMap(
					CreditsRecordFate.init(rawValue:))
			else { return nil }
			self.init(
				progress: .erasingLocally(LocalErasure(credits: credits)), began: began,
				device: device)
		}
	}

	var stored: [String: Any] {
		switch progress {
		case .askingCredits:
			[Field.step: Step.askingCredits.rawValue, Field.began: began]
		case .erasingLocally(let local):
			[
				Field.step: Step.erasingLocally.rawValue, Field.began: began,
				Field.credits: local.credits.rawValue,
			]
		}
	}
}
