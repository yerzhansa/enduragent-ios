#if DEBUG
	import EnduragentCoachFixtures
	import SwiftUI

	struct FixtureTrainingPeerDebugView: View {
		let peer: FixtureTrainingPeer
		@State private var receipt = "waiting"
		@State private var failure: String?

		var body: some View {
			Button("Peer signs in as athlete A") { replace(.athleteA) }
				.accessibilityIdentifier("fixture.peerA")
			Button("Peer signs in as athlete B") { replace(.athleteB) }
				.accessibilityIdentifier("fixture.switchAthlete")
			Button("Peer signs in again as athlete A") { replace(.rotatedA) }
				.accessibilityIdentifier("fixture.peerRotateA")
			Button("Peer saves a rejected token") { replace(.rejected) }
				.accessibilityIdentifier("fixture.peerReject")
			Button("Peer saves a token without an identity") { replace(.unavailable) }
				.accessibilityIdentifier("fixture.peerUnavailable")
			Button("Peer deletes the training connection") {
				do { try peer.delete() } catch { failure = String(describing: error) }
			}
			.accessibilityIdentifier("fixture.peerDelete")
			ForEach(FixtureSignInOutcome.allCases, id: \.self) { outcome in
				Button("Next sign-in: \(outcome.rawValue)") { peer.signIn.next = outcome.outcome }
					.accessibilityIdentifier("fixture.nextSignIn.\(outcome.rawValue)")
			}
			Button("Revocation goes offline") { peer.signIn.revocation = .offline }
				.accessibilityIdentifier("fixture.revocationOffline")
			Button("Hold next athlete A profile read") { peer.holdNextProfile() }
				.accessibilityIdentifier("fixture.peerHoldProfile")
			Button("Release held profile read") { Task { await peer.releaseProfile() } }
				.accessibilityIdentifier("fixture.peerReleaseProfile")
			Text("Peer training receipts")
				.accessibilityIdentifier("fixture.peerReceipt")
				.accessibilityValue(receipt)
				.task { await observeReceipt() }
			if let failure { Text(failure).accessibilityIdentifier("fixture.peerFailure") }
		}

		private func replace(_ key: FixtureTrainingPeer.Key) {
			do { try peer.replace(key) } catch { failure = String(describing: error) }
		}

		private func observeReceipt() async {
			do {
				while !Task.isCancelled {
					receipt = try peer.report()
					try await Task.sleep(for: .seconds(1))
				}
			} catch is CancellationError {
			} catch { failure = String(describing: error) }
		}
	}
#endif
