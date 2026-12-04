import EnduragentCoach
import EnduragentCoachFixtures
import Foundation
import Testing

@testable import Enduragent

@MainActor
@Suite(.serialized, FixtureTestScope())
struct TrainingSettingsTests {
	let harness = FixtureLaunchTests()

	@Test func persistenceAndCancelledReplacementKeepConversationHistoryAndPreferences()
		async throws
	{
		let connection: IntervalsConnection
		let turns: [TurnView]
		let history: HistoryList
		let draft: Draft
		do {
			let services = try harness.services()
			let model = await harness.model(services)
			model.continueNotice()
			await model.trainingSettings.signIn()
			try #require(model.didConnect)
			model.continueConnect()
			await model.agreeAndStartChatting()
			try await harness.observed(model)
			await model.chooseLanguage(.fixed(.fr))
			try await model.waitForStatus { $0.language == .fixed(.fr) }
			model.draft.text = TutorialCopy.weekQuestion
			await model.send()
			_ = try await harness.settledTurn(model)
			await model.newConversation()
			try await until { model.chat?.opening.showsWelcome == true }
			await model.loadHistory()
			history = model.history
			model.draft.text = "How did Saturday go"
			await model.send()
			_ = try await harness.settledTurn(model)
			turns = try #require(model.chat?.turns)
			model.draft.text = "Is Thursday still on?"
			model.draftChanged(from: "")
			draft = model.draft
			connection = try #require(try services.fixture?.secrets.intervalsConnection())
			model.open(.settings)
			model.open(.training)
		}
		let (services, defaults) = try await harness.relaunch(.keep)
		let model = await fixtureModel(
			environment: AppEnvironment(services: services, defaults: defaults))
		try await harness.observed(model)
		model.open(.settings)
		model.open(.training)
		let editor = model.trainingSettings
		let signIn = try #require(services.fixture).trainingPeer.signIn
		signIn.next = .canceled
		await editor.signIn()
		#expect(editor.receipt == .kept(nil))
		#expect(signIn.requests.count == 1)
		signIn.next = .denied
		await editor.signIn()
		#expect(editor.receipt?.saveNotice?.key == Catalog.connectErrorSignInDenied)
		#expect(try services.fixture?.secrets.intervalsConnection() == connection)
		#expect(signIn.exchangedCodes.isEmpty)
		editor.dismiss()
		#expect(model.navigation == [.settings, .training])
		#expect(model.route == .chat)
		#expect(model.languagePreference == .fixed(.fr))
		#expect(model.draft == draft)
		#expect(model.chat?.turns == turns)
		await model.loadHistory()
		#expect(model.history == history)
		model.navigation.removeAll()
		model.draft.text = TutorialCopy.weekQuestion
		await model.send()
		_ = try await harness.settledTurn(model, at: 1)
		#expect(try await lastClaim(model) == connectionAccount(connection))
	}

	@Test func replacementFailureRotationAndDisconnectReachNextTurn() async throws {
		let model = try await connectedModel()
		let fixture = try #require(model.services.fixture)
		let previous = try #require(try fixture.secrets.intervalsConnection())
		let identity = try await model.services.coach.creditsIdentity()
		let setup = model.status.setup
		let session = model.status.session
		let editor = model.trainingSettings
		fixture.trainingPeer.signIn.next = .grants(
			access: FixtureTrainingPeer.Key.rotatedA.secret)
		try #require(fixture.secretBacking).failNextWrite = true
		await editor.signIn()
		#expect(editor.receipt?.saveNotice?.key == Catalog.connectErrorNotSaved)
		#expect(editor.state == .viewing)
		#expect(try fixture.secrets.intervalsConnection() == previous)
		try await sendWeek(model, at: 0)
		#expect(try await lastClaim(model) == connectionAccount(previous))
		await editor.signIn()
		#expect(editor.receipt?.saveNotice?.key == Catalog.planViewEndedSaved)
		let rotated = try #require(try fixture.secrets.intervalsConnection())
		#expect(rotated.id != previous.id)
		#expect(rotated.resolvedAthlete == previous.resolvedAthlete)
		try await sendWeek(model, at: 1)
		#expect(try await lastClaim(model) == connectionAccount(rotated))
		editor.requestDisconnect()
		#expect(try fixture.secrets.intervalsConnection() == rotated)
		await editor.cancelConfirmation()
		#expect(try fixture.secrets.intervalsConnection() == rotated)
		#expect(fixture.trainingPeer.signIn.revoked.isEmpty)
		editor.requestDisconnect()
		await editor.confirm()
		try await model.waitForStatus { $0.training == .unconnected }
		#expect(try fixture.secrets.intervalsConnection() == nil)
		#expect(editor.state == .viewing)
		#expect(editor.receipt == .disconnected(.revoked))
		#expect(fixture.trainingPeer.signIn.revoked == [FixtureTrainingPeer.Key.rotatedA.secret])
		try await sendWeek(model, at: 2)
		#expect(try await lastClaim(model) == "unconnected")
		#expect(model.chat?.turns.count == 3)
		#expect(try await model.services.coach.creditsIdentity() == identity)
		#expect(model.status.setup == setup)
		#expect(model.status.session == session)
		await model.loadHistory()
		#expect(model.history == .loaded([]))
	}

	@Test func ownerConfirmationKeepsOldReviewUnauthorized() async throws {
		let model = try await connectedModel()
		let token = try await harness.presentedReview(on: model, connect: false)
		_ = try await harness.settledTurn(model)
		let fixture = try #require(model.services.fixture)
		let previous = try #require(try fixture.secrets.intervalsConnection())
		let editor = model.trainingSettings
		fixture.trainingPeer.signIn.next = .grants(
			access: FixtureTrainingPeer.Key.athleteB.secret)
		await editor.signIn()
		let ada = try #require(IntervalsAthleteID(rawValue: "i1001"))
		let bo = try #require(IntervalsAthleteID(rawValue: "i2002"))
		#expect(editor.state == .confirmingOwner(current: ada, new: bo))
		await editor.cancelConfirmation()
		#expect(try fixture.secrets.intervalsConnection() == previous)
		#expect(fixture.trainingPeer.signIn.revoked == [FixtureTrainingPeer.Key.athleteB.secret])
		#expect(model.chat?.review?.controls == .armed(.approveOrCancel, token))
		await editor.signIn()
		await editor.confirm()
		try await model.waitForStatus {
			if case .connected(let summary, _) = $0.training {
				return summary.athleteName == "Bo Lind"
			}
			return false
		}
		#expect(
			try fixture.secrets.intervalsConnection()?.resolvedAthlete
				== IntervalsAthleteID(rawValue: "i2002"))
		try await harness.approvalIsBlockedForTheChangedAthlete(on: model, using: token)
		#expect(
			!fixture.intervals.calls.contains {
				if case .createEvent = $0 { return true }
				return false
			})
	}

	@Test func leavingTheSwitchQuestionRevokesTheWaitingGrant() async throws {
		let model = try await connectedModel()
		_ = try await harness.presentedReview(on: model, connect: false)
		_ = try await harness.settledTurn(model)
		let fixture = try #require(model.services.fixture)
		let previous = try #require(try fixture.secrets.intervalsConnection())
		let editor = model.trainingSettings
		fixture.trainingPeer.signIn.next = .grants(
			access: FixtureTrainingPeer.Key.athleteB.secret)
		await editor.signIn()
		guard case .confirmingOwner = editor.state else {
			Issue.record("expected the switch question, got \(editor.state)")
			return
		}
		editor.dismiss()
		#expect(editor.state == .viewing)
		try await until {
			fixture.trainingPeer.signIn.revoked == [FixtureTrainingPeer.Key.athleteB.secret]
		}
		#expect(try fixture.secrets.intervalsConnection() == previous)
	}

	@Test(arguments: [true, false])
	func savedDisplayFailuresHaveCorrectionAndRetryRoutes(rejected: Bool) async throws {
		let services = try harness.services()
		let fixture = try #require(services.fixture)
		fixture.intervals.fail(
			.profile,
			with: IntervalsError(code: "http", details: "unavailable", status: rejected ? 401 : 503)
		)
		let model = await harness.model(services)
		await model.agreeAndStartChatting()
		try await harness.observed(model)
		model.open(.settings)
		model.open(.training)
		let editor = model.trainingSettings
		await editor.signIn()
		try await model.waitForStatus {
			if case .connected(let summary, _) = $0.training {
				return summary.action != nil || $0.training.offersSignIn
			}
			return false
		}
		#expect(editor.receipt?.saveNotice?.key == Catalog.planViewEndedSaved)
		let summary = try #require(model.connected)
		let saved = try #require(try fixture.secrets.intervalsConnection())
		if rejected {
			#expect(summary.notice?.key == Catalog.connectErrorRejected)
			#expect(summary.action == nil)
			#expect(model.status.training.offersSignIn)
			#expect(try fixture.secrets.intervalsConnection() == saved)
		} else {
			let action = try #require(summary.action)
			#expect(summary.notice?.key == Catalog.connectErrorProfileUnavailable)
			fixture.intervals.restore(.profile)
			await model.performTrainingDisplay(action)
			try await model.waitForStatus {
				if case .connected(let summary, _) = $0.training {
					return summary.today?.fitness == 42
				}
				return false
			}
			#expect(model.connected?.connectionID == saved.id)
			#expect(try fixture.secrets.intervalsConnection()?.credential == saved.credential)
			#expect(editor.receipt?.saveNotice?.key == Catalog.planViewEndedSaved)
		}
		#expect(model.navigation == [.settings, .training])
	}

	@Test func leavingDuringAFailedSignInLeavesNoStaleResult() async throws {
		let model = try await connectedModel()
		let fixture = try #require(model.services.fixture)
		let gate = fixture.intervals.hold(.profile)
		defer { Task { await gate.release() } }
		let editor = model.trainingSettings
		fixture.trainingPeer.signIn.next = .grants(
			access: FixtureTrainingPeer.Key.rotatedA.secret)
		try #require(fixture.secretBacking).failNextWrite = true
		let saving = Task { await editor.signIn() }
		defer { saving.cancel() }
		try await gate.waitForRead()
		editor.dismiss()
		#expect(editor.isSaving)
		await gate.release()
		try await until { !editor.isSaving }
		#expect(editor.receipt == nil)
		#expect(editor.state == .viewing)
	}

	@Test func unconnectedNoticeOpensConnectAboveChat() async throws {
		let model = await harness.model(try harness.services())
		await model.agreeAndStartChatting()
		try await harness.observed(model)
		try await model.waitForStatus { $0.training == .unconnected }
		let notice = try #require(model.status.training.notice)
		#expect(notice.key == Catalog.connectMissing)
		await model.perform(try #require(notice.actions.first))
		#expect(model.route == .chat)
		#expect(model.navigation == [.training])
		#expect(model.status.training.offersSignIn)
		#expect(model.trainingSettings.state == .viewing)
	}

	private func connectedModel() async throws -> ShellModel {
		let model = await harness.model(try harness.services())
		await model.agreeAndStartChatting()
		try await harness.observed(model)
		model.open(.settings)
		model.open(.training)
		await model.trainingSettings.signIn()
		try await model.waitForStatus {
			if case .connected(let summary, _) = $0.training { return summary.today?.fitness == 42 }
			return false
		}
		return model
	}

	private func sendWeek(_ model: ShellModel, at index: Int) async throws {
		model.draft.text = TutorialCopy.weekQuestion
		await model.send()
		_ = try await harness.settledTurn(model, at: index)
	}

	private func lastClaim(_ model: ShellModel) async throws -> String {
		let snapshot = try await model.services.coach.recordSyncProbe().snapshot()
		return try #require(snapshot.rows.last { $0.kind == "turnClaim" }?.account)
	}

	private func connectionAccount(_ connection: IntervalsConnection) -> String {
		"intervals:\(connection.id.rawValue.uuidString):\(connection.resolvedAthlete?.rawValue ?? "unresolved")"
	}
}
