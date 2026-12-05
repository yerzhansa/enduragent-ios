# Enduragent iOS 1.1: App Store submission text (draft)

This draft covers what [yerzhansa/enduragent-ios#363](https://github.com/yerzhansa/enduragent-ios/pull/363) changes in the public text. #363 took the conversation, memory, saved plan and the app's other records off CloudKit, because Apple's DPLA 3.3.3(D) bans health information in iCloud. Starting in 1.1, records are saved on the iPhone and in its backups, and they don't sync to other devices. Keys stay in iCloud Keychain. The copy that 1.0 and 1.0.1 kept in iCloud stays there until the athlete deletes it in iOS Settings.

The version number, the build, and the other 1.1 changes are not decided yet. Each place they go is marked `<OPERATOR: …>`. The text below doesn't mention HealthKit or the rebrand.

This text assumes #363 ships in 1.1, after 1.0.1 (11). The in-app Your data copy (`yourData.iCloudCopy`) names 1.0 and 1.0.1 as the versions that used iCloud. So build 11 has to be archived at `ea536aa3`, the merge of #361. Today's `origin/main` already includes #363. If #363 ships in 1.0.1 instead, this text replaces the 1.0.1 text, and `yourData.iCloudCopy` changes in all 17 catalogs.

The wording follows `yourData.stored`, `yourData.iCloudCopy` and `yourData.confirm.body` in `packages/i18n/catalogs/en.json`. The operator hasn't yet decided whether 1.1 deletes the copy that 1.0 and 1.0.1 left in iCloud. If 1.1 gets that purge, change the legacy-copy sentences here, in the catalogs, and on the website before submitting.

## Before Submit for Review

1. **Deploy the website privacy page for 1.1.** The app, the intervals.icu consent page and App Review all link to `https://enduragent.icu/privacy.html`. [yerzhansa/enduragent-website#27](https://github.com/yerzhansa/enduragent-website/pull/27) rewrites the iPhone section: records stay on the iPhone from 1.1, and the 1.0 and 1.0.1 copy stays in iCloud until deleted. Merge and deploy it before you submit 1.1.
2. **Check the store fields this file doesn't hold.** In App Store Connect, look for "iCloud", "sync" and "other iPhones" in the subtitle, promotional text and keywords. Make sure no screenshot shows the Your data screen.
3. **No CloudKit schema deploy.** 1.1 doesn't use CloudKit, and `RELEASE.md` has no CloudKit step.

## What's New in 1.1

```text
<OPERATOR: the other 1.1 changes>
Your conversation, memory and saved plan now stay on your iPhone and in its backups. They no longer sync to your other iPhones through iCloud. If you used Enduragent 1.0 or 1.0.1 while signed in to iCloud, the old copy stays in your iCloud until you delete it in iOS Settings under iCloud storage.
```

The privacy policy's "Changes to this policy" section promises that release notes name material data changes, so this line has to stay.

## App Store description

Only the YOUR DATA paragraph changes from 1.0.1:

```diff
-Your conversation, memory and saved plan are stored on your iPhone and in your private iCloud, so they follow you to your other iPhones. Your keys are stored in the iOS Keychain. Settings > Your data > Delete everything removes all of it. Before the first reply, the app asks your permission to send your messages, your memory and the training data you connect to OpenRouter and the model provider. The app has no ads and no analytics.
+Your conversation, memory, saved plan and settings are saved on your iPhone and in its backups. They don't sync to your other devices. Your keys are saved in iCloud Keychain. Settings > Your data > Delete everything deletes them from your iPhone, your keys from iCloud Keychain, and your Credits record. If you used Enduragent 1.0 or 1.0.1 while signed in to iCloud, a copy is still in your iCloud. This version no longer uses it. You can delete it in iOS Settings under iCloud storage. Before the first reply, the app asks your permission to send your messages, your memory and the training data you connect to OpenRouter and the model provider. The app has no ads and no analytics.
```

"Delete everything removes all of it" is gone because it is no longer true. Delete everything doesn't delete existing iPhone backups or the 1.0 and 1.0.1 copy in iCloud.

Full text to paste:

```text
Enduragent is an AI cycling coach in a chat on your iPhone. It reads your training data from intervals.icu and answers questions about your fitness, your rides and your plan.

WHAT THE COACH DOES
• Answers questions about your training, including fitness, fatigue and form.
• Reviews a recorded activity at brief, default or deep depth.
• Suggests today's workout and proposes changes to your calendar.
• Builds a training plan for a goal, with phases, weekly hours, power zones and FTP test weeks, and checks whether an FTP or W/kg goal is realistic for your experience.
• Keeps a memory of your goals and preferences between conversations.

YOU APPROVE EVERY CALENDAR CHANGE
The coach never writes to intervals.icu on its own. Each proposed change appears as a workout review that shows the workouts it adds or changes and the workouts it keeps. Nothing is saved to your calendar until you approve the review. A training plan is saved only when you confirm it, and saving a plan never changes the calendar.

WHAT YOU NEED
• An intervals.icu account, for training data and calendar changes. Tap Sign in with intervals.icu and allow access on intervals.icu's own page. Enduragent never sees your intervals.icu password, and Disconnect in Settings revokes its access. You can skip this step and chat without training data.
• Credits for the coach's built-in model. Each iPhone gets a free starter amount. When they run out, buy more in the app: packs of 401, 802 or 1,606 Credits.

YOUR DATA
Your conversation, memory, saved plan and settings are saved on your iPhone and in its backups. They don't sync to your other devices. Your keys are saved in iCloud Keychain. Settings > Your data > Delete everything deletes them from your iPhone, your keys from iCloud Keychain, and your Credits record. If you used Enduragent 1.0 or 1.0.1 while signed in to iCloud, a copy is still in your iCloud. This version no longer uses it. You can delete it in iOS Settings under iCloud storage. Before the first reply, the app asks your permission to send your messages, your memory and the training data you connect to OpenRouter and the model provider. The app has no ads and no analytics.

ALSO IN THE APP
• History keeps past conversations to read.
• Settings has Feedback, a Diagnostics file you share only on purpose, and About.

NOT MEDICAL ADVICE
Enduragent gives training suggestions, not medical advice, and is not a substitute for a doctor or a certified coach. Check with a doctor before big changes to your training.

Enduragent is not affiliated with intervals.icu or OpenRouter.
```

## App Privacy

No change. Answer the questionnaire from `release/app-privacy.json` as `RELEASE.md` step 6 says: tracking No, and the six types it lists (Health, Fitness, Other User Content, User ID, Purchase History, Customer Support) with their purposes and linked values.

- The file names no iCloud or CloudKit storage. The developer can't read a CloudKit private database, so the 1.0 and 1.0.1 copy was never a collected type.
- Each listed type is something a coaching turn sends to OpenRouter and the model provider, something the Credits service keeps, or a feedback note. #363 changes none of them.
- The privacy policy URL stays `https://enduragent.icu/privacy.html`.

## App Review Information

The sign-in fields and the 1.0.1 notes carry over. The notes make no iCloud or CloudKit claim. Recheck each step against the 1.1 build, then replace the `WHAT CHANGED IN 1.0.1` paragraph with:

```text
WHAT CHANGED IN 1.1
<OPERATOR: the other 1.1 changes>
Athlete records no longer use iCloud or CloudKit. The conversation, memory and saved plan stay on the iPhone and in its backups. Only the app's keys use iCloud Keychain. A copy that 1.0 or 1.0.1 left in the athlete's iCloud stays until the athlete deletes it in iOS Settings under iCloud storage, and Settings > Your data says so.
```
