import EnduragentCoach
import SwiftUI

struct TrainingSettingsView: View {
	var model: ShellModel
	var settings: TrainingSettingsModel

	var body: some View {
		Form {
			Section {
				TrainingConnectionResultView(
					model: model, identifierPrefix: "training",
					athleteIdentifier: "training.athlete")
			}
			if model.status.training.offersSignIn {
				IntervalsSignInSection(model: model, identifierPrefix: "training")
					.disabled(settings.isSaving)
			}
			if model.status.training.canDisconnect {
				Section {
					Button(say(Catalog.settingsTrainingDisconnect), role: .destructive) {
						settings.requestDisconnect()
					}
					.accessibilityIdentifier("training.disconnect")
				}
				.disabled(settings.isSaving)
			}
			if settings.isSaving { ProgressView() }
		}
		.navigationTitle(say(Catalog.settingsTrainingTitle))
		.navigationBarTitleDisplayMode(.inline)
		.modifier(TrainingConnectionConfirmation(model: model, settings: settings))
		.onDisappear { settings.dismiss() }
	}

	private func say(_ key: CatalogKey) -> String { model.phrasebook.say(key) }
}
