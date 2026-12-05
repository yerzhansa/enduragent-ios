import Foundation
import ToolSupport

struct SimulatorRun {
	let id: String
	let udid: String
}

extension UpgradeStoresCommand {
	static let appSources = ["apps/ios", "tools/Sources/ToolSupport"]
	static let bundleID = "icu.enduragent.app"
	static let mirroringTimeout: TimeInterval = 300

	func touchWithCloudKit(
		_ generated: String, scenarios: [String], as device: String, in scratch: String
	) throws -> String {
		let build = NodePath.join(scratch, "DerivedData")
		try require(
			"xcodegen", ["generate", "--spec", NodePath.join(scratch, "apps/ios/project.yml")])
		try require(
			"xcodebuild",
			[
				"build", "-quiet", "-project",
				NodePath.join(scratch, "apps/ios/Enduragent.xcodeproj"),
				"-scheme", "Enduragent", "-configuration", "Debug", "-sdk", "iphonesimulator",
				"-destination", "generic/platform=iOS Simulator", "-derivedDataPath", build,
				"CODE_SIGN_IDENTITY=-", "CODE_SIGN_STYLE=Manual", "DEVELOPMENT_TEAM=",
				"PROVISIONING_PROFILE_SPECIFIER=",
			])
		let touched = NodePath.join(scratch, "touched")
		let run = try createSimulator(build: build)
		let outcome = Result {
			for scenario in scenarios {
				try touch(
					NodePath.join(generated, scenario), into: NodePath.join(touched, scenario),
					as: device, on: run, build: build)
			}
		}
		let cleaned = Result { _ = try sim(["cleanup", run.id], build: build) }
		try outcome.get()
		try cleaned.get()
		return touched
	}

	private func touch(
		_ stores: String, into touched: String, as device: String, on run: SimulatorRun,
		build: String
	) throws {
		try sim(["install", run.id], build: build)
		let container = try Subprocess().capture(
			"xcrun", ["simctl", "get_app_container", run.udid, Self.bundleID, "data"])
		let records = NodePath.join(container, "Library/Application Support/EnduragentCoach")
		try copyStores(from: stores, to: records)
		for (key, value) in [
			("enduragent.deviceId", ["-string", device]),
			("enduragent.onboardingCompleted", ["-bool", "YES"]),
		] {
			try require(
				"xcrun",
				["simctl", "spawn", run.udid, "defaults", "write", Self.bundleID, key] + value)
		}
		try require("xcrun", ["simctl", "launch", run.udid, Self.bundleID])
		try awaitMirroring(NodePath.join(records, Self.syncedStore))
		try require("xcrun", ["simctl", "terminate", run.udid, Self.bundleID])
		try copyStores(from: records, to: touched)
		try require("xcrun", ["simctl", "uninstall", run.udid, Self.bundleID])
	}

	private func awaitMirroring(_ store: String) throws {
		let deadline = Date().addingTimeInterval(Self.mirroringTimeout)
		while Date() < deadline {
			let tables = try Subprocess().capture(
				"sqlite3", ["-cmd", ".timeout 5000", store, ".tables"])
			if tables.contains("ANSCK") { return }
			Thread.sleep(forTimeInterval: 1)
		}
		throw UpgradeStoreFailure(
			description:
				"the app did not mirror \(store) through CloudKit within \(Int(Self.mirroringTimeout)) seconds"
		)
	}

	private func createSimulator(build: String) throws -> SimulatorRun {
		let created = try sim(["create", "upgrade-stores"], build: build)
		let lines = created.split(separator: "\n").map { $0.split(separator: " ").map(String.init) }
		guard lines.count >= 2, let id = lines[0].last, let udid = lines[1].last,
			lines[0].first == "run", lines[1].first == "simulator"
		else {
			throw UpgradeStoreFailure(description: "sim create printed no run:\n\(created)")
		}
		return SimulatorRun(id: id, udid: udid)
	}

	@discardableResult
	private func sim(_ arguments: [String], build: String) throws -> String {
		let printed = try Subprocess().capture(
			"swift",
			["run", "--quiet", "--package-path", NodePath.join(root, "tools"), "sim"]
				+ ["--build-folder", build] + arguments)
		try Console.complain(printed)
		return printed
	}
}
