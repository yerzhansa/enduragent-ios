import Foundation

extension CredentialVault {
	package func storeCreditsKey(_ key: NonEmptySecret, mintedFor token: UUID) throws {
		let stored = try keychain(.creditsAccount) {
			guard var account = try store.creditsAccount(), account.appAccountToken == token else {
				return false
			}
			account.key = key.value
			try store.storeCreditsAccount(account)
			return true
		}
		guard stored else { throw CreditsFailure.accountChanged }
		accessUpdate.yield()
	}

	package func storeRecovery(key: NonEmptySecret, appAccountToken: UUID)
		throws(AccessUnavailable)
	{
		try keychain(.creditsAccount) {
			try store.storeCreditsAccount(
				CreditsAccount(appAccountToken: appAccountToken, key: key.value))
		}
		accessUpdate.yield()
	}

	package func creditsKey() throws(AccessUnavailable) -> NonEmptySecret? {
		try keychain(.creditsAccount) { try store.creditsAccount()?.key }.flatMap(
			NonEmptySecret.init)
	}

	package func creditsIdentity() throws(AccessUnavailable) -> CreditsIdentity {
		let account = try keychain(.creditsAccount) { try store.creditsAccount() }
		return CreditsIdentity(
			appAccountToken: account?.appAccountToken,
			hasCreditsKey: account?.key.flatMap(NonEmptySecret.init) != nil)
	}

	package func eraseSecrets() throws {
		try store.deleteEverything()
	}

	package func forgetCreditsAccount() throws(AccessUnavailable) {
		try keychain(.creditsAccount) { try store.delete(.creditsAccount) }
		accessUpdate.yield()
	}

	package func prepareCreditsAccount() throws(AccessUnavailable) -> UUID {
		try keychain(.creditsAccount) { try store.prepareCreditsAccount().appAccountToken }
	}

	#if DEBUG
		package func replaceAppAccountToken() throws(AccessUnavailable) {
			try keychain(.creditsAccount) {
				let account = CreditsAccount(
					appAccountToken: UUID(), key: try store.creditsAccount()?.key)
				try store.storeCreditsAccount(account)
			}
		}
	#endif
}
