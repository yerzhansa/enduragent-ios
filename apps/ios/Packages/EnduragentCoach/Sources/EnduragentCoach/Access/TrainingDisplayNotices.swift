extension IntervalsSummary {
	public var notice: AthleteNotice? {
		let key: CatalogKey
		switch profile {
		case .waiting: key = Catalog.connectProfileWaiting
		case .failed(.credentialRejected): key = Catalog.connectErrorRejected
		case .failed(.requestRejected):
			return AthleteNotice(
				key: Catalog.coachErrorIntervalsCredentials, vars: ["service": "intervals.icu"],
				actions: [])
		case .failed(.temporarilyUnavailable), .failed(.noConnection):
			key = Catalog.connectErrorProfileUnavailable
		case .available(let athlete):
			switch athlete.wellness {
			case .waiting: key = Catalog.connectWellnessWaiting
			case .failed(.requestRejected): key = Catalog.connectErrorWellnessRejected
			case .failed(.temporarilyUnavailable): key = Catalog.connectErrorWellnessUnavailable
			case .available(.noData): key = Catalog.connectWellnessEmpty
			case .available(.day): return nil
			}
		}
		return AthleteNotice(key: key, actions: [])
	}

	public var action: TrainingDisplayAction? {
		switch profile {
		case .failed(.temporarilyUnavailable), .failed(.noConnection): .retry(connectionID)
		case .available(let athlete) where athlete.wellness == .failed(.temporarilyUnavailable):
			.retry(connectionID)
		case .failed, .available, .waiting: nil
		}
	}

	var needsSignIn: Bool {
		switch profile {
		case .failed(.credentialRejected), .failed(.requestRejected): true
		case .available(let athlete): athlete.wellness == .failed(.requestRejected)
		case .failed, .waiting: false
		}
	}
}

extension CredentialOutcome where Summary == IntervalsSummary {
	public var saveNotice: AthleteNotice? {
		let key: CatalogKey
		switch self {
		case .replaced: key = Catalog.planViewEndedSaved
		case .disconnected(.revoked?): key = Catalog.settingsTrainingDisconnectedRevoked
		case .disconnected(.notConfirmed?): key = Catalog.settingsTrainingDisconnectedNotRevoked
		case .disconnected(.keyRemoved?): key = Catalog.settingsTrainingDisconnectedKeyRemoved
		case .failedPreviousKept(.signIn(.denied), _): key = Catalog.connectErrorSignInDenied
		case .failedPreviousKept(.signIn(.unreachable), _):
			key = Catalog.connectErrorSignInUnreachable
		case .failedPreviousKept(.signIn, _): key = Catalog.connectErrorSignInFailed
		case .failedPreviousKept(.secureStorage, nil): key = Catalog.connectErrorConnectionNotSaved
		case .failedPreviousKept(.secureStorage, _?): key = Catalog.connectErrorNotSaved
		case .kept, .disconnected(nil), .refused: return nil
		}
		return AthleteNotice(key: key, actions: [])
	}
}

extension TrainingStatus {
	public var notice: AthleteNotice? {
		switch self {
		case .unconnected: AthleteNotice(key: Catalog.connectMissing, actions: [.connectTraining])
		case .connected(let summary, _): summary.notice
		case .unavailable(let failure):
			AthleteNotice(key: failure.trainingNoticeKey, actions: [])
		}
	}

	public var action: TrainingDisplayAction? {
		switch self {
		case .connected(let summary, _): summary.action
		case .unavailable(.secureStorageLocked), .unavailable(.secureStorageUnavailable):
			.retryStorage
		case .unconnected, .unavailable: nil
		}
	}

	public var offersSignIn: Bool {
		switch self {
		case .connected(let summary, _): summary.needsSignIn
		case .unavailable(.secureStorageLocked), .unavailable(.secureStorageUnavailable): false
		case .unconnected, .unavailable: true
		}
	}

	public var canDisconnect: Bool {
		switch self {
		case .connected, .unavailable(.intervalsSignInRequired): true
		case .unconnected, .unavailable: false
		}
	}
}

extension AccessUnavailable {
	fileprivate var trainingNoticeKey: CatalogKey {
		switch self {
		case .recordStorageUnavailable: Catalog.coachHistoryDiskFull
		case .secureStorageLocked: Catalog.connectErrorStorageLocked
		case .secureStorageUnavailable: Catalog.connectErrorStorageUnavailable
		case .malformedStoredCredential: Catalog.connectErrorStorageMalformed
		case .intervalsSignInRequired: Catalog.connectErrorSignInRequired
		case .notConfigured: Catalog.connectMissing
		case .openRouterKeyRejected: Catalog.creditsErrorAccessRejected
		case .providerConsentRequired: Catalog.accessErrorProviderConsentRequired
		case .trainingIdentityUnverified(let failure): AthleteNotices.notice(for: failure).key
		}
	}
}
