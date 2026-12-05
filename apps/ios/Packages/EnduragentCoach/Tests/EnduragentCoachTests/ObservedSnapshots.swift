import EnduragentCoach
import Synchronization

final class ObservedSnapshots: Sendable {
	private let snapshots = Mutex<[ChatSnapshot]>([])
	private let task = Mutex<Task<Void, Never>?>(nil)

	init(_ stream: AsyncStream<ChatSnapshot>) {
		task.withLock {
			$0 = Task { [weak self] in
				for await snapshot in stream {
					self?.snapshots.withLock { $0.append(snapshot) }
				}
			}
		}
	}

	deinit { task.withLock { $0?.cancel() } }

	var latest: ChatSnapshot? { snapshots.withLock { $0.last } }
	var count: Int { snapshots.withLock { $0.count } }
}
