import EnduragentCoach
import SwiftUI

struct ConnectView: View {
	var model: ShellModel

	var body: some View {
		NavigationStack {
			Form {
				TrainingConnectionResultView(
					model: model, identifierPrefix: "connect",
					athleteIdentifier: "connect.athleteName")
				if !model.didConnect || model.status.training.offersSignIn {
					IntervalsSignInSection(model: model, identifierPrefix: "connect")
				}
				if model.didConnect {
					Button(model.phrasebook.say(Catalog.languageContinue)) {
						model.continueConnect()
					}
					.accessibilityIdentifier("connect.continue")
				} else {
					Button(model.phrasebook.say(Catalog.onboardingConnectSkip, [:])) {
						model.skipConnect()
					}
					.accessibilityIdentifier("connect.skip")
				}
				if model.trainingSettings.isSaving { ProgressView() }
			}
			.disabled(model.trainingSettings.isSaving)
			.modifier(
				TrainingConnectionConfirmation(model: model, settings: model.trainingSettings))
		}
	}
}

extension ShellModel {
	func wellnessLine(_ key: CatalogKey, value: Double?) -> String {
		displayLocale.say(key, ["value": value.map { .decimal($0, .whole) } ?? "—"])
	}
}
