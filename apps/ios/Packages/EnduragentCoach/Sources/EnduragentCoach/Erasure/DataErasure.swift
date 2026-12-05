import Foundation

public enum ErasureScope: Sendable, Equatable {
	case everything
	case keepingCreditsRecord
}

public enum ErasureStart: Sendable, Equatable {
	case begun(ErasureRun)
	case busy
}

public enum ErasureStep: String, Sendable, Equatable, CaseIterable {
	case deviceRecords
	case files
	case keychain
}

public enum ErasureOutcome: Sendable, Equatable {
	case done(CreditsRecordFate)
	case notStarted
	case tryLater
	case creditsUnconfirmed
	case notFinished(ErasureStep, resume: ErasureRun)
}

extension Coach {
	public func beginErasure(_ device: DeviceDefaults, _ scope: ErasureScope) async -> ErasureStart
	{
		guard await isIdle() else { return .busy }
		let progress: ErasureProgress =
			switch scope {
			case .everything: .askingCredits
			case .keepingCreditsRecord: .erasingLocally(LocalErasure(credits: .kept))
			}
		let run = ErasureRun(progress: progress, began: clock.now, device: device)
		device.mark(run)
		return .begun(run)
	}

	public func finishUnconfirmedErasure(_ device: DeviceDefaults) async {
		guard let cutoff = device.unsweptRecordCutoff else {
			device.dropUnresumableErasure()
			return
		}
		do {
			_ = try await ledger.erase(.synced, writtenBefore: cutoff)
		} catch {
			diagnostics.record(.erasureNotFinished(.deviceRecords, FailureCode(error)))
			return
		}
		device.unmark()
	}

	public func continueErasure(_ run: ErasureRun) async -> ErasureOutcome {
		let local: LocalErasure
		switch run.progress {
		case .askingCredits:
			do {
				try await credits.erase()
			} catch {
				run.device.unmark()
				diagnostics.record(.erasureNotStarted(FailureCode(error)))
				return ErasureOutcome(refusal: error)
			}
			local = LocalErasure(credits: .erased)
		case .erasingLocally(let resumed):
			local = resumed
		}
		await lifecycle(.willTerminate)
		return await eraseFromThisPhone(local, of: run)
	}

	private func eraseFromThisPhone(_ local: LocalErasure, of start: ErasureRun) async
		-> ErasureOutcome
	{
		let run = ErasureRun(
			progress: .erasingLocally(local), began: start.began, device: start.device)
		run.device.mark(run)
		do {
			_ = try await ledger.erase(.synced)
			_ = try await ledger.erase(.deviceLocal)
		} catch {
			return stopped(at: .deviceRecords, error, run)
		}
		do {
			try await support.eraseFiles()
			try await catalogs.eraseCache()
		} catch {
			return stopped(at: .files, error, run)
		}
		do {
			try await vault.eraseSecrets()
		} catch {
			return stopped(at: .keychain, error, run)
		}
		run.device.erase()
		return .done(local.credits)
	}

	private func stopped(at step: ErasureStep, _ error: any Error, _ run: ErasureRun)
		-> ErasureOutcome
	{
		diagnostics.record(.erasureNotFinished(step, FailureCode(error)))
		return .notFinished(step, resume: run)
	}

	private func isIdle() async -> Bool {
		guard host.isIdle else { return false }
		for mailbox in mailboxes.values where await mailbox.holdsWork {
			return false
		}
		return true
	}
}

extension ErasureOutcome {
	fileprivate init(refusal: any Error) {
		switch refusal as? CreditsFailure {
		case .unauthorized?:
			self = .creditsUnconfirmed
		case .rateLimited?, .unavailable?:
			self = .tryLater
		default:
			self = .notStarted
		}
	}
}
