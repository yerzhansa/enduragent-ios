#if DEBUG
	import EnduragentCoach
	import EnduragentCoachFixtures
	import Foundation

	enum FirstWeekFixture {
		static let today: CivilDate = "1998-06-15"
		static let creditsKey = "fixture-credits-key"
		static let tomorrow: CivilDate = "1998-06-16"
		static let weekArguments = #"{"oldest":"\#(today.adding(days: -6).rawValue)"}"#

		static let weekSummary =
			"This week has Tuesday sweet spot, 1 h, Training Load 72, and Saturday group ride, 2 h 10 min, Training Load 118. Two solid rides with a quieter stretch between them."

		static let rememberReply = "Noted. I'll remember you ride with a group on Saturdays."

		static let earlierSummary = "Summary of the earlier conversation."

		static let summaryReply: [ScriptedEvent] = [.text(earlierSummary), .finish(reason: .stop)]

		static let longReplyLines = 100

		static let longReply = (1...longReplyLines).map { "Day \($0). " + weekSummary }
			.joined(separator: "\n")

		static let workout =
			#"{"name":"Endurance with tempo","steps":[{"type":"warmup","duration":{"value":10,"unit":"minutes"},"power":{"kind":"percent_ftp","low":55,"high":65}},{"type":"ramp","duration":{"value":10,"unit":"minutes"},"power":{"kind":"percent_ftp","low":60.5,"high":80.5},"cadence":{"value":90},"label":"Warmup ramp 1.5"},{"type":"set","repeat":2,"interval":{"type":"interval","duration":{"value":10,"unit":"minutes"},"power":{"kind":"watts","low":190.5,"high":225.5},"cadence":{"low":85,"high":95}},"recovery":{"type":"recovery","duration":{"value":5,"unit":"minutes"},"power":{"kind":"zone","low":1,"high":2}}},{"type":"cooldown","duration":{"value":10,"unit":"minutes"},"power":{"kind":"percent_ftp","low":55,"high":65}}]}"#

		static let preparationArguments =
			#"{"preparation":{"kind":"complete","changes":[{"kind":"add-cycling","date":"\#(tomorrow.rawValue)","workout":\#(workout)}]}}"#

		static let preparation: [ScriptedEvent] = [
			.toolCall(
				name: ToolName.prepareWorkoutChanges.rawValue, arguments: preparationArguments),
			.finish(reason: .toolCalls),
		]

		static func install(on secrets: ICloudKeychainStore) throws {
			try secrets.storeCreditsAccount(
				CreditsAccount(
					appAccountToken: secrets.prepareCreditsAccount().appAccountToken,
					key: creditsKey))
		}

		static func installReviewSeedConnection(on secrets: ICloudKeychainStore) throws {
			guard let athlete = IntervalsAthleteID(rawValue: FixtureStorePolicy.reviewSeedAthlete)
			else {
				throw FixtureLaunchError.unknownArgument(
					key: "seedAthlete", value: FixtureStorePolicy.reviewSeedAthlete)
			}
			try secrets.storeIntervalsConnection(
				IntervalsConnection(
					id: ConnectionID(rawValue: FixtureStorePolicy.reviewSeedConnection),
					credential: .oauth(access: FixtureTrainingPeer.Key.athleteA.secret),
					selection: .keyOwner, resolvedAthlete: athlete))
		}

		static let oldIntervalsKey = "fixture-old-intervals-api-key"

		static func installOldIntervalsKey(on secrets: ICloudKeychainStore) throws {
			guard let athlete = IntervalsAthleteID(rawValue: FixtureStorePolicy.reviewSeedAthlete)
			else {
				throw FixtureLaunchError.unknownArgument(
					key: "oldIntervalsKey", value: FixtureStorePolicy.reviewSeedAthlete)
			}
			try secrets.storeIntervalsConnection(
				IntervalsConnection(
					id: ConnectionID(), credential: .apiKey(oldIntervalsKey), selection: .keyOwner,
					resolvedAthlete: athlete))
		}

		static let packs = [
			CreditPack(id: "icu.enduragent.app.credits.small", credits: Credits(units: 401)),
			CreditPack(id: "icu.enduragent.app.credits.medium", credits: Credits(units: 802)),
			CreditPack(id: "icu.enduragent.app.credits.large", credits: Credits(units: 1606)),
		]
		static let prices = [
			"icu.enduragent.app.credits.small": "$4.99",
			"icu.enduragent.app.credits.medium": "$9.99",
			"icu.enduragent.app.credits.large": "$19.99",
		]

		static func install(on credits: FakeCreditsClient) {
			credits.grantResult = .success(.minted(Credits(units: 200)))
			credits.catalogResult = .success(
				PackCatalog(
					purchasesEnabled: true, scale: CreditScale(creditsPerUsd: 100), packs: packs))
			credits.balanceResult = .success(CreditBalance(credits: Credits(units: 200)))
		}

		static func install(
			_ purchase: FixturePurchaseOutcome, on credits: FakeCreditsClient,
			store: FakeCreditsStore
		) {
			credits.claimResult = .success(.toppedUp(creditsAdded: packs[0].credits))
			switch purchase {
			case .added:
				store.answer = .purchased
			case .pending:
				store.answer = .pending
			case .cancel:
				store.answer = .canceled
			case .fail:
				store.answer = .failed
			case .notAddedYet:
				credits.claimResult = .failure(.unavailable)
			case .refused:
				credits.claimResult = .failure(.banned)
			case .notForSale:
				credits.catalogResult = .success(
					PackCatalog(
						purchasesEnabled: false, scale: CreditScale(creditsPerUsd: 100),
						packs: packs))
			}
		}

		static func script(for text: String, offersTrainingTools: Bool) -> [ScriptedEvent] {
			let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
			if SlashRouting.parse(trimmed) == .review {
				return [
					.text(
						"Saturday group ride on 1998-06-13, 2 h 10 min, Training Load 118. It sat a little above your Fatigue of 49 against Fitness 42. Keep the next ride easier."
					),
					.finish(reason: .stop),
				]
			}
			if trimmed.lowercased().hasPrefix("remember that") {
				return [.text(rememberReply), .finish(reason: .stop)]
			}
			if isWorkoutRequest(trimmed) {
				guard offersTrainingTools else {
					return [.text(trainingDataMissing), .finish(reason: .stop)]
				}
				return preparation + [
					.text("I've prepared the ride. Confirm to add it."),
					.finish(reason: .stop),
				]
			}
			return [.text(weekSummary), .finish(reason: .stop)]
		}

		static func weekSummaryByWord() -> [ScriptedEvent] {
			let words = weekSummary.split(separator: " ")
			var script = words.enumerated().map { index, word in
				ScriptedEvent.text(index == words.count - 1 ? String(word) : word + " ")
			}
			script.append(.finish(reason: .stop))
			return script
		}

		private static func isWorkoutRequest(_ text: String) -> Bool {
			let lowered = text.lowercased()
			return lowered.contains("endurance ride") || lowered.contains("60 minute endurance")
		}
	}
#endif
