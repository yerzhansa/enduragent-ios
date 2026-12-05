import Foundation
import SwiftData
import Synchronization

extension ModelContainerHandle {
	package static let syncedStoreFileName = "synced-records.store"
	package static let localStoreFileName = "local-records.store"

	package static func applicationSupportDirectory() throws -> URL {
		let root = try FileManager.default.url(
			for: .applicationSupportDirectory,
			in: .userDomainMask,
			appropriateFor: nil,
			create: true
		)
		let directory = root.appending(path: "EnduragentCoach", directoryHint: .isDirectory)
		try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
		return directory
	}

	package static func synced(directory: URL) throws -> ModelContainerHandle {
		try shared(name: "synced-records", storeURL: directory.appending(path: syncedStoreFileName))
	}

	package static func deviceLocal(directory: URL) throws -> ModelContainerHandle {
		try shared(name: "local-records", storeURL: directory.appending(path: localStoreFileName))
	}

	private static func shared(name: String, storeURL: URL) throws -> ModelContainerHandle {
		let storeURL = storeURL.standardizedFileURL.resolvingSymlinksInPath()
		return try openHandles.withLock { handles in
			if let handle = handles[storeURL]?.handle { return handle }
			let handle = try make(name: name, storeURL: storeURL)
			handles[storeURL] = HeldHandle(handle)
			return handle
		}
	}

	private static let openHandles = Mutex<[URL: HeldHandle]>([:])

	package static func uncached(storeURL: URL) throws -> ModelContainerHandle {
		try make(name: storeURL.lastPathComponent, storeURL: storeURL)
	}

	private static func make(name: String, storeURL: URL) throws -> ModelContainerHandle {
		let schema = Schema([StoredAthleteRecord.self])
		let parent = storeURL.deletingLastPathComponent()
		try FileManager.default.createDirectory(at: parent, withIntermediateDirectories: true)
		let configuration = ModelConfiguration(
			name,
			schema: schema,
			url: storeURL,
			cloudKitDatabase: .none
		)
		return ModelContainerHandle(
			container: try ModelContainer(for: schema, configurations: [configuration]))
	}
}

private final class HeldHandle {
	weak var handle: ModelContainerHandle?

	init(_ handle: ModelContainerHandle) {
		self.handle = handle
	}
}
