import EnduragentCoach
import SwiftUI

struct IntervalsSignInSection: View {
	var model: ShellModel
	let identifierPrefix: String

	var body: some View {
		Section {
			Text(say(Catalog.connectDisclosureData))
				.accessibilityIdentifier("\(identifierPrefix).disclosure.data")
			Text(say(Catalog.connectDisclosureAi))
				.accessibilityIdentifier("\(identifierPrefix).disclosure.ai")
			Text(say(Catalog.connectDisclosureRevoke))
				.accessibilityIdentifier("\(identifierPrefix).disclosure.revoke")
			Link(say(Catalog.aboutPrivacyPolicy), destination: About.privacyPolicy)
				.accessibilityIdentifier("\(identifierPrefix).privacy")
		}
		Section {
			Button(say(Catalog.connectSignIn)) {
				Task { await model.trainingSettings.signIn() }
			}
			.accessibilityIdentifier("\(identifierPrefix).signIn")
		}
	}

	private func say(_ key: CatalogKey) -> String { model.phrasebook.say(key) }
}
