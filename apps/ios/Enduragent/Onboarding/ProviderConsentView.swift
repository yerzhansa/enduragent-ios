import EnduragentCoach
import SwiftUI

struct ProviderConsentView: View {
	var model: ShellModel

	var body: some View {
		NavigationStack {
			Form {
				Section {
					if let challenge = model.consentChallenge {
						Text(
							say(
								Catalog.onboardingConsentBody,
								[
									"model": challenge.target.entry.details.displayName,
									"provider": challenge.target.entry.details.provider.name,
								])
						)
						.accessibilityIdentifier("consent.body")
					}
					Text(say(Catalog.onboardingConsentHealth))
						.font(.footnote)
						.accessibilityIdentifier("consent.health")
					Link(say(Catalog.aboutPrivacyPolicy), destination: About.privacyPolicy)
						.accessibilityIdentifier("consent.privacy")
				} header: {
					Text(say(Catalog.onboardingConsentTitle))
						.font(.title.bold())
						.foregroundStyle(Color.primary)
						.textCase(nil)
						.accessibilityAddTraits(.isHeader)
				}
				if model.consentNotSaved {
					Section {
						Label {
							Text(say(Catalog.onboardingConsentSaveFailed))
						} icon: {
							Image(systemName: "exclamationmark.circle")
								.foregroundStyle(.red)
						}
						.accessibilityIdentifier("consent.error")
					}
				}
				#if DEBUG
					FixtureConsentDebugView(model: model)
				#endif
			}
			.safeAreaBar(edge: .bottom) {
				ProviderConsentActions(model: model)
			}
			.disabled(model.isRecordingConsent)
		}
	}

	private func say(_ key: CatalogKey, _ variables: [String: String] = [:]) -> String {
		model.phrasebook.say(key, variables)
	}
}

private struct ProviderConsentActions: View {
	var model: ShellModel

	var body: some View {
		VStack(spacing: 4) {
			if case .onboarding(.consentDeferred) = model.route {
				accept(identifier: "consent.resume")
			} else {
				accept(identifier: "consent.accept")
				Button(model.phrasebook.say(Catalog.onboardingConsentDecline)) {
					Task { await model.declineConsent() }
				}
				.controlSize(.large)
				.accessibilityIdentifier("consent.decline")
			}
		}
		.padding(.horizontal, 20)
		.padding(.vertical, 12)
	}

	private func accept(identifier: String) -> some View {
		Button {
			Task { await model.acceptConsent() }
		} label: {
			Text(model.phrasebook.say(Catalog.onboardingConsentAccept))
				.frame(maxWidth: .infinity)
		}
		.buttonStyle(.borderedProminent)
		.controlSize(.large)
		.accessibilityIdentifier(identifier)
	}
}
