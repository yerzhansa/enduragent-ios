import EnduragentCoach
import Observation

@MainActor
@Observable
final class TrainingSettingsModel {
	enum State: Equatable {
		case viewing
		case saving
		case savingAway
		case confirmingOwner(current: IntervalsAthleteID, new: IntervalsAthleteID)
		case confirmingDisconnect
	}

	private(set) var state: State = .viewing
	private(set) var receipt: CredentialOutcome<IntervalsSummary>?
	private let coach: Coach

	init(coach: Coach) {
		self.coach = coach
	}

	var isSaving: Bool { state == .saving || state == .savingAway }

	func signIn() async {
		guard !isSaving else { return }
		await change(.signIn)
	}

	func requestDisconnect() {
		guard !isSaving else { return }
		receipt = nil
		state = .confirmingDisconnect
	}

	func confirm() async {
		switch state {
		case .confirmingOwner:
			await change(.confirmAthleteSwitch)
		case .confirmingDisconnect:
			await change(.disconnect)
		case .viewing, .saving, .savingAway:
			return
		}
	}

	func cancelConfirmation() async {
		switch state {
		case .confirmingOwner:
			await change(.keep)
		case .confirmingDisconnect:
			state = .viewing
		case .viewing, .saving, .savingAway:
			return
		}
	}

	func dismiss() {
		if case .confirmingOwner = state {
			Task { [coach] in _ = await coach.changeTraining(.keep) }
		}
		receipt = nil
		state = isSaving ? .savingAway : .viewing
	}

	private func change(_ intent: IntervalsConnectionChange) async {
		receipt = nil
		state = .saving
		let result = await coach.changeTraining(intent)
		guard state == .saving else {
			state = .viewing
			return
		}
		receipt = result
		if case .refused(.differentAthlete(let current, let new)) = result {
			state = .confirmingOwner(current: current, new: new)
		} else {
			state = .viewing
		}
	}
}
