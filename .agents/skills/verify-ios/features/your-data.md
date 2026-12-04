# Your data

Your data is the Settings section after Support. Its one row, Delete everything, opens a screen that deletes the athlete's data from this iPhone, iCloud Keychain and the Credits service. The coach's `DataErasure` run asks the Credits service first, then deletes both record stores, the files, every Keychain item of the app's service, a saved build 9 OpenRouter key and choice included, and the app's settings. Records never sync to another device; they live in this iPhone's stores and in its backups, and only the keys sync, through iCloud Keychain.

## Sub-features

- `your-data-section` shows the `Your data` header after Support and the row `settings.yourData`, labeled `Delete everything`.
- `your-data-screen` shows, in order, `yourData.stored`, `Your conversation, memory, saved plan and settings are saved on this iPhone and in its backups. They don't sync to your other devices. Your keys are saved in iCloud Keychain.`, `yourData.keeps`, `Your intervals.icu account and workouts stay on intervals.icu.`, and `yourData.iCloudCopy`, `If you used Enduragent 1.0 or 1.0.1 while signed in to iCloud, a copy is still in your iCloud. This version no longer uses it. You can delete it in iOS Settings under iCloud storage.`, then the destructive `yourData.delete`. Delete everything opens an alert titled `Delete everything?` with the confirm body, `Delete everything` and `Cancel`.
- `your-data-busy` shows `Wait for the coach to finish, then try again.` under the button while a turn, a memory save or a review write runs, or while a message waits to join the next one. Nothing is deleted.
- `your-data-done` replaces the app with the deleting screen, `yourData.progress`, `Deleting…` and `yourData.progressTime`, `This can take up to a minute.`, then `Everything is deleted from this iPhone, iCloud Keychain and the Credits service.` and `yourData.continue`. Continue reopens the app on the Connect step as on a fresh install, with a new device id. After onboarding the chat is empty.
- `your-data-not-started` shows `Nothing was deleted. Connect to the internet and try again.` when the Credits service gives no answer. `yourData.tryAgain` asks again. `yourData.cancel` returns to the chat with the conversation intact.
- `your-data-try-later` shows `Nothing was deleted. The Credits service is busy right now. Try again later.` when the Credits service answers 429 or 503, with the same `yourData.tryAgain` and `yourData.cancel`.
- `your-data-credits-unconfirmed` shows `Nothing was deleted. The Credits service couldn't confirm that this iPhone owns your Credits record, so the record stays there. You can still delete everything else from this iPhone and iCloud Keychain.` when the Credits service answers 401, with `yourData.deleteHere`, `Delete everything else`, and `yourData.cancel`. Delete everything else runs the local steps without asking the Credits service again and ends with `Everything else is deleted from this iPhone and iCloud Keychain. Your Credits record stays on the Credits service. No one holds its key, so no one can use it.`
- `your-data-not-finished` shows `Not everything was deleted from this iPhone. Try again.` when a step on this iPhone fails after the Credits service confirmed. Try again resumes without asking the Credits service again.
- `your-data-resume` opens the deleting screen at launch when the app was killed mid-run, finishes the run, and shows the outcome. A run that 1.0.1 left in progress resumes the same way. A 1.0.1 marker that still waited on iCloud means the records 1.0.1 promised to delete can be back on this iPhone: before the shell opens, launch erases the synced records written before the run began, keeps the history written since, and then removes the marker. A marker that decodes to nothing is dropped.

## How to get to it (user POV)

- Finish setup or choose Skip, then accept provider consent.
- Tap the gear icon labeled Settings, scroll below Support, and tap Delete everything.
- Tap `yourData.delete`, then Delete everything in the alert.

## Driving it with sim and XCUITest

Follow the [index](./README.md) setup. `-EnduragentFixtureErasure` sets the fake Credits erase answer and can hold the record delete: `erased` (the default) confirms, `unreachable` makes the Credits service fail, `device-records-held` confirms and then holds the device-local record delete, so the run stays on Deleting until the app is killed, `refused` makes the Credits service answer 401, and `rate-limited` makes it answer 429. `unreachable` gives no answer. After Continue, the fixture reopens with `-EnduragentFixtureStore keep`, so the reopened app sees the deleted state. Do not pass `-enduragent.onboardingCompleted YES` to see the Connect step after Continue: that argument cannot be deleted.

| Command | Observable result and attachment |
| --- | --- |
| `sim test <run id> YourDataProof/testDeleteEverythingOpensOnboardingAsAFreshInstall` | After one reply, the screen reads the stored, keeps and iCloud copy sentences in that order and Delete everything; the alert reads its title, body and Cancel; the done sentence and Continue follow; Continue shows the Connect step; after Skip and consent the chat reads `turns 0 settled 0` and no earlier reply. `your-data-screen-light`, `your-data-confirm-light`, `your-data-done-light`, `your-data-onboarding-after-light`. |
| `sim test <run id> YourDataProof/testUnreachableCreditsServiceDeletesNothing` | Launch with `-EnduragentFixtureErasure unreachable`. The not-started sentence shows with Try again and Cancel; Try again shows it again; Cancel returns to the chat with `turns 1 settled 1` and the week reply. `your-data-not-started-light`, `your-data-not-started-chat-light`. |
| `sim test <run id> YourDataProof/testKilledRunResumesOnTheNextLaunch` | Launch with `-EnduragentFixtureErasure device-records-held`. Deleting and the one-minute line show; the app is killed and reopened with the store kept and `erased`; it opens on the deleting screen, not the chat, and shows the done sentence; Continue shows the Connect step. `your-data-deleting-light`, `your-data-resumed-done-light`. |
| `sim test <run id> YourDataProof/testAnUnconfirmedCreditsRecordOffersToDeleteEverythingElse` | Launch with `refused`. The credits-unconfirmed sentence shows with Delete everything else and Cancel, and no Try again; Delete everything else shows the credits-kept done sentence; Continue and onboarding show an empty chat. `your-data-credits-unconfirmed-light`, `your-data-credits-kept-done-light`. |
| `sim test <run id> YourDataProof/testABusyCreditsServiceSaysToTryAgainLater` | Launch with `rate-limited`. The try-later sentence shows with Try again and Cancel; Cancel returns to the chat with `turns 1 settled 1`. `your-data-try-later-light`. |

The package suites `CreditsErasureTests`, `StoreErasureTests` and `DataErasureTests` prove the Credits call, each store's delete, the busy guard and a run that stops after each step and resumes. The hosted `KeychainErasureTests` proves on the simulator that one delete removes synchronized and this-device-only Keychain items of the app's service and leaves another service's items. `make test-app` and CI skip it. Run it after every change to `SecretStore.swift` or `KeychainQuery`, on your own simulator, from the repository root:

```sh
make test-keychain SIMULATOR=<udid of your enduragent-verify simulator> DERIVED_DATA=/tmp/enduragent-dd/<task>-keychain
```

It passes when the log shows `✔ Test deleteEverythingRemovesSynchronizedAndThisDeviceOnlyItemsOfTheService() passed`. A line saying the test was skipped means `ENDURAGENT_KEYCHAIN_TESTS` did not reach the test runner.

## Gotchas

- Never run Delete everything outside fixture mode on a device that holds real keys. It deletes the app's iCloud Keychain items on every device signed in to the same Apple Account.
- Delete everything does not touch the iCloud copy that 1.0 and 1.0.1 left. The athlete deletes it in iOS Settings under iCloud storage, as `yourData.iCloudCopy` says.
- The busy state has no XCUITest proof. `DataErasureTests.aRunningTurnOrAnOpenMessageWindowRefusesToBegin` covers it.
- `your-data-not-finished` has no XCUITest proof. `DataErasureTests.aRunStoppedAtAStepResumesAfterRelaunchWithoutAskingCreditsAgain` covers each step.
