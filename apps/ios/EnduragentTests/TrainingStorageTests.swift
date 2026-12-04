import EnduragentCoach
import EnduragentCoachFixtures
import Foundation
import Testing

@testable import Enduragent

@MainActor
@Suite(.serialized, FixtureTestScope())
struct TrainingStorageTests {
	let harness = FixtureLaunchTests()

	@Test(arguments: [FixtureKeychainPolicy.unlocked, .locked, .unavailable, .malformedIntervals])
	func storageGuidanceRoutesThroughShellAndKeepsSavedConversation(policy: FixtureKeychainPolicy)
		async throws
	{
		let turns: [TurnView]
		do {
			let services = try harness.services()
			let model = await harness.model(services)
			await model.appear()
			model.continueNotice()
			if policy == .unlocked {
				model.skipConnect()
			} else {
				await model.trainingSettings.signIn()
				model.continueConnect()
			}
			await model.agreeAndStartChatting()
			try await harness.observed(model)
			model.draft.text = "Remember that I ride with a group on Saturdays"
			await model.send()
			_ = try await harness.settledTurn(model)
			turns = try #require(model.chat?.turns)
		}
		let (reopenedServices, defaults) = try await harness.relaunch(.keep, keychain: policy)
		let reopened = await fixtureModel(
			environment: AppEnvironment(
				services: reopenedServices, defaults: defaults))
		try await harness.observed(reopened)
		reopened.open(.settings)
		reopened.open(.training)
		#expect(reopened.route == .chat)
		#expect(reopened.chat?.turns == turns)
		#expect(reopened.navigation == [.settings, .training])
		let training = reopened.status.training
		let fixture = try #require(reopenedServices.fixture)
		let notice = try #require(training.notice)
		switch policy {
		case .unlocked:
			#expect(notice.key == Catalog.connectMissing)
			#expect(training.offersSignIn)
			#expect(!training.canDisconnect)
			#expect(notice.actions == [.connectTraining])
		case .locked, .unavailable:
			#expect(
				notice.key
					== (policy == .locked
						? Catalog.connectErrorStorageLocked
						: Catalog.connectErrorStorageUnavailable))
			#expect(!training.offersSignIn)
			let retry = try #require(training.action)
			#expect(retry == .retryStorage)
			try #require(fixture.secretBacking).locked = false
			try #require(fixture.secretBacking).unavailable = false
			await reopened.performTrainingDisplay(retry)
			try await reopened.waitForStatus {
				guard case .connected(let summary, _) = $0.training else { return false }
				return summary.today?.fitness == 42
			}
			#expect(reopened.status.notice == nil)
			#expect(reopened.status.training.notice == nil)
		case .malformedIntervals:
			#expect(notice.key == Catalog.connectErrorStorageMalformed)
			#expect(training.offersSignIn)
			reopened.navigation.removeAll()
			reopened.draft.text = "Read my training"
			await reopened.send()
			let failed = try await harness.settledTurn(reopened, at: 1)
			guard case .failed(let result) = failed.state else {
				Issue.record("The malformed training item did not produce a correction notice")
				return
			}
			#expect(result.notice?.key == Catalog.connectErrorStorageMalformed)
			await reopened.perform(try #require(result.notice?.actions.first))
			#expect(reopened.route == .chat)
			#expect(reopened.navigation == [.training])
			#expect(reopened.trainingSettings.state == .viewing)
			#expect(reopened.status.training == training)
			await reopened.trainingSettings.signIn()
			try await reopened.waitForStatus {
				guard case .connected(let summary, _) = $0.training else { return false }
				return summary.today?.fitness == 42
			}
			#expect(
				reopened.trainingSettings.receipt?.saveNotice?.key == Catalog.planViewEndedSaved)
		case .empty, .nativeProof, .oldIntervalsKey:
			Issue.record("This matrix covers training storage, not missing model access")
		}
		#expect(reopened.route == .chat)
		#expect(reopened.chat?.turns.first == turns.first)
		#expect(!notice.sentence(in: reopened.displayLocale).contains("fixture-malformed-secret"))
	}

	@Test func anOldAPIKeyAsksForSignInAndSigningInKeepsTheConversation() async throws {
		let services = try harness.services(keychain: .oldIntervalsKey)
		let fixture = try #require(services.fixture)
		let model = await harness.model(services)
		await model.appear()
		model.continueNotice()
		model.skipConnect()
		await model.agreeAndStartChatting()
		try await harness.observed(model)
		try await model.waitForStatus { $0.training == .unavailable(.intervalsSignInRequired) }
		let training = model.status.training
		#expect(training.notice?.key == Catalog.connectErrorSignInRequired)
		#expect(training.offersSignIn)
		#expect(training.canDisconnect)
		model.draft.text = TutorialCopy.weekQuestion
		await model.send()
		let failed = try await harness.settledTurn(model)
		guard case .failed(let result) = failed.state else {
			Issue.record("A turn with the old API key did not ask for sign-in")
			return
		}
		#expect(result.notice?.key == Catalog.connectErrorSignInRequired)
		#expect(fixture.intervals.calls.isEmpty)
		await model.perform(try #require(result.notice?.actions.first))
		#expect(model.navigation == [.training])
		await model.trainingSettings.signIn()
		try await model.waitForStatus {
			guard case .connected(let summary, _) = $0.training else { return false }
			return summary.today?.fitness == 42
		}
		#expect(
			try fixture.secrets.intervalsConnection()?.credential
				== .oauth(access: FixtureTrainingPeer.Key.athleteA.secret))
		#expect(fixture.trainingPeer.signIn.revoked.isEmpty)
		model.navigation.removeAll()
		model.draft.text = TutorialCopy.weekQuestion
		await model.send()
		let answered = try await harness.settledTurn(model, at: 1)
		#expect(replyText(answered.state) == FirstWeekFixture.weekSummary)
		#expect(model.chat?.turns.first?.id == failed.id)
	}
}
