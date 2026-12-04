# Enduragent iOS 1.0.1 (11): App Store submission

Version `1.0.1`, build `11`, bundle id `icu.enduragent.app`. The app name stays Enduragent; the rebrand waits for 1.1.

Changes since the live 1.0 (tag `ios-1.0-10`, commit `18433504`):

- [yerzhansa/enduragent-ios#360](https://github.com/yerzhansa/enduragent-ios/pull/360): Sign in with intervals.icu (OAuth 2.0 with PKCE) replaces the API key field, Disconnect revokes access on intervals.icu, and intervals.icu requests that come back 429 are retried at most twice.
- [yerzhansa/enduragent-ios#362](https://github.com/yerzhansa/enduragent-ios/pull/362): the separate health notice screen is gone. Its line, "Training suggestions, not medical advice.", now sits on the "Your coach uses AI" consent card, which names OpenRouter and the model provider in two sentences and links the privacy policy. An install that already agreed is not asked again.
- [yerzhansa/enduragent-ios#361](https://github.com/yerzhansa/enduragent-ios/pull/361), this PR: a canceled task no longer sends its request to intervals.icu. Before, a token exchange in a canceled task could still reach intervals.icu, depending on timing.

This text assumes #362 merges before build 11 is archived. If it ships in 1.1 instead, revert the commit that added this paragraph.

## Before Submit for Review

1. **Prove a live sign-in on the TestFlight build.** Tests and fixtures cover the sign-in, and intervals.icu accepts the callback for client 1928. A signed build has not yet signed in end to end. On build 11 from TestFlight:
   - Sign in with intervals.icu with the demo account. Check that Connect shows `Athlete i490320` with Fitness, Fatigue and Form.
   - Reach a coach reply that uses the demo data.
   - Disconnect, and check that intervals.icu no longer lists Enduragent among the demo account's connected apps.

   If the sheet stays on intervals.icu after OK, the callback didn't reach the app. Don't submit.
2. **Publish an accurate privacy page.** The app, the intervals.icu consent page and App Review all link to `https://enduragent.icu/privacy.html`. Its iPhone section still says the app reads intervals.icu "with your key", that "Your intervals.icu key" is in the Keychain, and that you can sign in with your own OpenRouter account. 1.0 (10) already removed the OpenRouter account, and 1.0.1 removes the key.
   - The website branch `docs/privacy-policy-dec-2026` (commit `b96e5b4`) rewrites that section. It isn't pushed.
   - It says Delete everything "asks intervals.icu to revoke Enduragent's OAuth access". The iPhone app doesn't do that. Delete everything only deletes the app's Keychain items, and only Settings › intervals.icu › Disconnect revokes access. Before publishing, either reword the draft, or add the revoke to Delete everything in a later build.
3. **Replace screenshot 04.** The live `04-access-method.png` shows an Access method screen with Sign in with OpenRouter, which the app no longer has. Capture the current Credits screen for iPhone 6.9" (1320 × 2868) and 6.3" (1206 × 2622), as step 5 of "Fill the version page" in `RELEASE.md` describes.
4. **Check the demo account.** It must log in with email and password only, with no Google, Apple or Strava button and no emailed code. Recent activities and wellness give the coach something to read.
5. **Make the 1.0.1 version** in App Store Connect and select build 11 under Build once it finishes processing. The three Credits packs were approved with 1.0 and don't need to be attached again.
6. **Check the keywords** in App Store Connect for "API key". The listing is English only in every storefront, so only the English description changes. The subtitle and promotional text don't mention a key and can stay.

The CloudKit schema needs no deploy: the one `@Model` type, `StoredAthleteRecord`, is unchanged since `ios-1.0-10`.

## What's New in 1.0.1

```text
Connect intervals.icu with Sign in with intervals.icu instead of pasting an API key. The connection to intervals.icu is more reliable and retries on its own when intervals.icu is busy. Setup is one screen shorter: the health note is now part of the AI consent screen.
```

An athlete who connected with an API key in 1.0 sees "intervals.icu now needs you to sign in. The old API key is no longer used. Your conversation, History and memory stay saved." in the app, so the notes don't repeat it.

## App Store description

Only the first bullet under WHAT YOU NEED changes:

```diff
-• An intervals.icu account and its API key, for training data and calendar changes. You can skip this step and chat without training data.
+• An intervals.icu account, for training data and calendar changes. Tap Sign in with intervals.icu and allow access on intervals.icu's own page. Enduragent never sees your intervals.icu password, and Disconnect in Settings revokes its access. You can skip this step and chat without training data.
```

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
Your conversation, memory and saved plan are stored on your iPhone and in your private iCloud, so they follow you to your other iPhones. Your keys are stored in the iOS Keychain. Settings > Your data > Delete everything removes all of it. Before the first reply, the app asks your permission to send your messages, your memory and the training data you connect to OpenRouter and the model provider. The app has no ads and no analytics.

ALSO IN THE APP
• History keeps past conversations to read.
• Settings has Feedback, a Diagnostics file you share only on purpose, and About.

NOT MEDICAL ADVICE
Enduragent gives training suggestions, not medical advice, and is not a substitute for a doctor or a certified coach. Check with a doctor before big changes to your training.

Enduragent is not affiliated with intervals.icu or OpenRouter.
```

## App Review Information

### Sign-in information

Tick **Sign-in required**. Type the demo account into these two App Store Connect fields yourself. Never put it in this file, a commit, a PR or a chat.

| Field | Value |
| --- | --- |
| User name | `<OPERATOR: email of the demo intervals.icu account for athlete i490320>` |
| Password | `<OPERATOR: password of that account>` |

### Notes

```text
WHAT CHANGED IN 1.0.1
Enduragent now connects to intervals.icu with Sign in with intervals.icu: OAuth 2.0 with PKCE in ASWebAuthenticationSession, on intervals.icu's own page. The API key field from 1.0 is gone. Enduragent has no account of its own. This sign-in only connects the athlete's existing intervals.icu training account so the coach can read their training data. It is not a login to Enduragent.

DEMO ACCOUNT
The user name and password above belong to a developer-owned intervals.icu test account, athlete i490320. Use them on the intervals.icu page in step 3.

HOW TO SIGN IN
1. Open the app. It opens on the Connect screen, which says what Enduragent reads from intervals.icu, that the training data a reply needs goes to an AI model provider, and that Disconnect in Settings revokes access. It links the privacy policy. Tap Sign in with intervals.icu.
2. iOS asks whether "Enduragent" may use "intervals.icu" to sign in. Tap Continue.
3. intervals.icu's login page opens in a secure sheet. Enter the demo user name and password and log in.
4. intervals.icu asks "Connect with Enduragent?" and lists Activities, Wellness Data, Calendar and Settings. Leave the permissions as shown and tap OK.
5. The sheet closes. The Connect screen shows the athlete's name, Athlete i490320, and Fitness, Fatigue and Form. Tap Continue.
6. The Credits screen adds the free starter credits. Tap Start chatting.
7. "Your coach uses AI" asks before anything is sent to the AI. It names OpenRouter and the model provider, lists what is sent (messages, coaching memory and connected training data), says "Training suggestions, not medical advice." and links the privacy policy. Tap Agree and continue. Not now keeps the chat closed until you agree.
8. Ask "How is my form today?" or send /status. The coach reads the demo athlete's data from intervals.icu. Approving a workout review adds that workout to the demo calendar, which is expected.

SKIP FOR NOW
Signing in is optional. On the Connect screen, Skip for now continues without intervals.icu, and the coach still chats without training data. To connect later, tap the gear icon at the top of Chat, then intervals.icu, then Sign in with intervals.icu.

DISCONNECT
Gear icon > intervals.icu > Disconnect, then Disconnect again to confirm. The app deletes its token and revokes its access on intervals.icu, and shows "Disconnected. Enduragent's access was revoked on intervals.icu."

CREDITS
Each iPhone gets the starter credits once. If this device already got them in an earlier review, the Credits screen says "This device already used its starter credits." Buy the 401 credits pack in the app; it is a sandbox purchase during review.
```

## Archive and upload

Do these on the operator Mac after this PR merges, in the order `RELEASE.md` gives. Pushing the tag and uploading need your go-ahead.

Archive from a new worktree at the merge commit, as 1.0 (10) was archived from `.worktrees/ios-1.0-10`. The main checkout has local changes and untracked folders, so `git status --porcelain` would not be empty there. Check that `git log -1 origin/main` is the merge of this PR before you add the worktree.

```bash
cd /Volumes/dev/projects/enduragent/ios
git fetch origin
git worktree add --detach .worktrees/ios-1.0.1-11 origin/main
cd .worktrees/ios-1.0.1-11
git status --porcelain
make check-closeout-final DESKTOP=/Volumes/dev/projects/enduragent/desktop
git tag ios-1.0.1-11
git push origin ios-1.0.1-11
make project
xcodebuild -project apps/ios/Enduragent.xcodeproj -scheme Enduragent -configuration Release -destination 'generic/platform=iOS' -archivePath /tmp/Enduragent-1.0.1-11.xcarchive -allowProvisioningUpdates DEVELOPMENT_TEAM=FA494ACVTF archive
xcodebuild -exportArchive -archivePath /tmp/Enduragent-1.0.1-11.xcarchive -exportPath /tmp/Enduragent-1.0.1-11-export -exportOptionsPlist ExportOptions.plist -allowProvisioningUpdates
xcrun altool --upload-app --type ios --file /tmp/Enduragent-1.0.1-11-export/Enduragent.ipa --apiKey <KEYID> --apiIssuer <ISSUER>
```

In Xcode instead of the last three commands: open `apps/ios/Enduragent.xcodeproj`, pick the Enduragent scheme and Any iOS Device (arm64), choose Product › Archive, then in Organizer choose Distribute App › App Store Connect › Upload.

After processing, do step 1 of "Before Submit for Review" on build 11 from TestFlight. Remove the worktree with `git worktree remove .worktrees/ios-1.0.1-11` once the build is submitted.
