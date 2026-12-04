import EnduragentCoach
import EnduragentCoachFixtures
import Foundation
import Testing

@testable import Enduragent

@MainActor
@Suite(.serialized, FixtureTestScope())
struct OnboardingConnectionTests {
	let harness = FixtureLaunchTests()

	@Test(arguments: FixtureTrainingDisplay.allCases)
	func savedResultAndDisplayRecoveryUseTheOnboardingEntryPoint(display: FixtureTrainingDisplay)
		async throws
	{
		var launch = harness.launch
		launch.trainingDisplay = display
		let services = try fixtureServices(launch, defaults: harness.defaults)
		let fixture = try #require(services.fixture)
		let model = await harness.model(services)
		await model.appear()
		model.continueNotice()
		await model.trainingSettings.signIn()
		try await model.waitForStatus {
			guard case .connected(let summary, _) = $0.training else { return false }
			return !summary.needsReadForProof
		}
		#expect(model.route == .onboarding(.connect))
		#expect(model.didConnect)
		#expect(model.trainingSettings.receipt?.saveNotice?.key == Catalog.planViewEndedSaved)
		let summary = try #require(model.connected)
		let saved = try #require(try fixture.secrets.intervalsConnection())
		switch display {
		case .profileRejected, .profileRequestRejected, .profileUnavailable, .profileOffline:
			#expect(summary.athleteName == nil)
			#expect(summary.today == nil)
		case .wellnessRejected, .wellnessUnavailable, .emptyWellness, .partialWellness:
			#expect(summary.athleteName == "Ada Kovač")
		}
		switch display {
		case .profileRejected:
			#expect(summary.notice?.key == Catalog.connectErrorRejected)
		case .profileRequestRejected:
			#expect(summary.notice?.key == Catalog.coachErrorIntervalsCredentials)
		case .profileUnavailable, .profileOffline:
			#expect(summary.notice?.key == Catalog.connectErrorProfileUnavailable)
		case .wellnessRejected:
			#expect(summary.notice?.key == Catalog.connectErrorWellnessRejected)
			#expect(summary.today == nil)
		case .wellnessUnavailable:
			#expect(summary.notice?.key == Catalog.connectErrorWellnessUnavailable)
			#expect(summary.today == nil)
		case .emptyWellness:
			#expect(summary.wellness == .available(.noData(on: "1998-06-15")))
			#expect(summary.notice?.key == Catalog.connectWellnessEmpty)
		case .partialWellness:
			#expect(summary.today?.fitness == 42)
			#expect(summary.today?.fatigue == nil)
			#expect(summary.today?.form == nil)
			#expect(summary.notice == nil)
		}
		switch display {
		case .emptyWellness, .partialWellness:
			#expect(summary.action == nil)
		case .profileOffline:
			let reads = fixture.intervals.count(of: .profile)
			await model.performTrainingDisplay(try #require(summary.action))
			#expect(fixture.intervals.count(of: .profile) > reads)
			#expect(model.connected?.profile == .failed(.noConnection))
			#expect(model.connected?.notice?.key == Catalog.connectErrorProfileUnavailable)
		case .profileRejected, .profileRequestRejected, .wellnessRejected:
			#expect(summary.action == nil)
			#expect(model.status.training.offersSignIn)
			await model.trainingSettings.signIn()
			try await model.waitForStatus {
				guard case .connected(let summary, _) = $0.training else { return false }
				return summary.today?.form == -7
			}
			#expect(model.connected?.notice == nil)
			#expect(model.trainingSettings.receipt?.saveNotice?.key == Catalog.planViewEndedSaved)
		case .profileUnavailable, .wellnessUnavailable:
			#expect(!model.status.training.offersSignIn)
			await model.performTrainingDisplay(try #require(summary.action))
			#expect(try fixture.secrets.intervalsConnection()?.id == saved.id)
			#expect(try fixture.secrets.intervalsConnection()?.credential == saved.credential)
			try await model.waitForStatus {
				guard case .connected(let summary, _) = $0.training else { return false }
				return summary.today?.form == -7
			}
			#expect(model.connected?.notice == nil)
			#expect(model.trainingSettings.receipt?.saveNotice?.key == Catalog.planViewEndedSaved)
		}
		model.continueConnect()
		#expect(model.route == .onboarding(.starter))
	}

	@Test func failedWriteKeepsThePreviousConnectionAvailableToContinue() async throws {
		let services = try harness.services()
		let fixture = try #require(services.fixture)
		let model = await harness.model(services)
		await model.appear()
		model.continueNotice()
		await model.trainingSettings.signIn()
		try await model.waitForStatus {
			guard case .connected(let summary, _) = $0.training else { return false }
			return summary.today?.fitness == 42
		}
		let previous = try #require(try fixture.secrets.intervalsConnection())
		fixture.trainingPeer.signIn.next = .grants(
			access: FixtureTrainingPeer.Key.rotatedA.secret)
		try #require(fixture.secretBacking).failNextWrite = true
		await model.trainingSettings.signIn()
		#expect(model.trainingSettings.receipt?.saveNotice?.key == Catalog.connectErrorNotSaved)
		#expect(model.trainingSettings.state == .viewing)
		#expect(model.didConnect)
		#expect(try fixture.secrets.intervalsConnection() == previous)
		model.continueConnect()
		#expect(model.route == .onboarding(.starter))
		await model.agreeAndStartChatting()
		model.draft.text = FirstWeekFixture.trainingDataDirective
		await model.send()
		#expect(
			replyText(try await harness.settledTurn(model).state)
				== "I can read Ada Kovač's training profile and calendar.")
		let records = try await services.coach.recordSyncProbe().snapshot()
		#expect(
			records.rows.last { $0.kind == "turnClaim" }?.account
				== "intervals:\(previous.id.rawValue.uuidString):i1001")
	}

	@Test func failedFirstSaveDoesNotClaimAPreviousConnection() async throws {
		var launch = harness.launch
		launch.credentialWriteFault = .failOnce
		let services = try fixtureServices(launch, defaults: harness.defaults)
		let model = await harness.model(services)
		await model.appear()
		model.continueNotice()
		await model.trainingSettings.signIn()
		let notice = try #require(model.trainingSettings.receipt?.saveNotice)
		#expect(
			notice.sentence(in: model.displayLocale) == "The connection wasn't saved. Try again.")
		#expect(!model.didConnect)
		#expect(model.status.training.offersSignIn)
		#expect(try services.fixture?.secrets.intervalsConnection() == nil)
	}
}

extension IntervalsSummary {
	fileprivate var needsReadForProof: Bool {
		if profile == .waiting { return true }
		if case .available(let profile) = profile { return profile.wellness == .waiting }
		return false
	}
}
