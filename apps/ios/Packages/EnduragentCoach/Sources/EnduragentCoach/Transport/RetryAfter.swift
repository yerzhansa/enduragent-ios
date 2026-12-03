import Foundation

package enum RetryAfter {
	package static func duration(in headers: [String: String]) -> Duration? {
		let named = Dictionary(
			headers.map { ($0.key.lowercased(), $0.value) }, uniquingKeysWith: { _, last in last })
		if let milliseconds = leadingInteger(named["retry-after-ms"]), milliseconds > 0 {
			return .milliseconds(milliseconds)
		}
		if let seconds = leadingInteger(named["retry-after"]), seconds > 0 {
			return .seconds(seconds)
		}
		return nil
	}

	private static func leadingInteger(_ raw: String?) -> Int? {
		guard let raw else { return nil }
		let digits = raw.trimmingCharacters(in: .whitespaces).prefix { $0.isASCII && $0.isNumber }
		return Int(digits)
	}
}
