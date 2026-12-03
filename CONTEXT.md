# Enduragent for iPhone

The native iPhone coach: a chat with an AI cycling coach that runs on the phone and reads training data from intervals.icu.

## Language

### Model access

**Credits**:
Units spent on the built-in model. Each iPhone gets a starter amount once, and the athlete can buy more in Credits packs.
_Avoid_: Balance, tokens, coins

**Credits pack**:
An amount of Credits sold as one In-App Purchase at one App Store price, such as 401 Credits for $4.99.
_Avoid_: Bundle, package, product, top-up

**Credits purchase**:
One App Store payment for one Credits pack. Its Credits count only after the Credits service adds them to the Credits record.
_Avoid_: Order, transaction, top-up

**Sandbox purchase**:
A Credits purchase paid with Apple's test money, as in TestFlight and App Review. It adds real Credits.
_Avoid_: Test purchase, fake purchase

**Refund**:
Apple returns the money for a Credits purchase, and the Credits service takes that purchase's Credits back. A second refund for Credits that were already spent bans the Credits record.
_Avoid_: Chargeback, reversal

**Credits record**:
What the Credits service keeps for the app's Credits: the Credits id, the Credits balance, and the record of the key it made. iPhones that share an iCloud Keychain share one Credits record.
_Avoid_: Account, Credits account

**Credits id**:
The random id the app makes for its Credits record. It is not the intervals.icu athlete id.
_Avoid_: Athlete id (in athlete text), user id

**Built-in model**:
The model Credits pay for, chosen by Enduragent and not by the athlete.
_Avoid_: Default model, our model

**Provider**:
The company that hosts a model, such as OpenRouter or Anthropic.
_Avoid_: Vendor, backend

### Training data

**Athlete**:
The person the coach works for, who signed in with intervals.icu.
_Avoid_: User, customer, account

**intervals.icu connection**:
The access Enduragent gets when the athlete signs in with intervals.icu, and the athlete it belongs to. It lets the coach read activities, wellness and athlete settings and add workouts to the calendar. Disconnect revokes it on intervals.icu and deletes it from the iPhone.
_Avoid_: Integration, link, intervals account, API key

**Sign in with intervals.icu**:
How the athlete connects intervals.icu: intervals.icu asks them to allow Enduragent's access, and the app saves only that access. The screen above it says what is read, that training numbers go to an AI model provider, and how to revoke it.
_Avoid_: Connect key, paste key, OAuth (in athlete text)

**Old API key**:
A personal intervals.icu API key saved by an earlier TestFlight build. The app never sends it again and asks the athlete to sign in. The conversation, History and memory stay.
_Avoid_: Legacy key (in athlete text)

**Training snapshot**:
The athlete's profile and latest wellness, read from intervals.icu for each turn and given to the coach. It is never saved, so no file the athlete shares holds one.
_Avoid_: Reference, cache, sync

**Activity**:
A recorded session read from intervals.icu.
_Avoid_: Ride, session, workout

**Activity review**:
The coach's read of one activity, at brief, default, or deep depth.
_Avoid_: Session review, analysis

### Conversation

**Conversation**:
The one ongoing chat between the athlete and the coach. There is never more than one.
_Avoid_: Chat, thread, session

**Archived conversation**:
A past conversation closed by New conversation and kept in History to read.
_Avoid_: Old chat, earlier chat, segment

**History**:
The list of archived conversations, kept to read and never continued.
_Avoid_: Archive, past chats, log

**Turn**:
One athlete message and the coach's work to answer it, from Send to a finished or stopped reply.
_Avoid_: Request, exchange, round

**Attempt**:
One try at answering a turn. The coach makes a few on its own, and Try again starts another.
_Avoid_: Run, call

**Notice**:
A sentence the app shows when something could not be done or needs the athlete, with the actions that fix it.
_Avoid_: Error, alert, banner, warning

**No-connection notice**:
The notice a turn shows when the iPhone had no internet connection for the model or the intervals.icu read: "No connection. Your message is kept. Try again when you're online." It offers Try again and names neither intervals.icu nor the model provider.
_Avoid_: Offline error, network error, airplane notice

**Try again**:
The action that repeats something that did not finish. For a turn, it answers the turn again and is offered only when nothing from the turn was saved; otherwise the notice asks for a new message. For feedback, it sends the same note again, and the feedback service keeps one copy.
_Avoid_: Retry, resend

**New conversation**:
The reset that archives the current conversation, saves memory, and shows the welcome. A waiting plan-save confirmation stays until it expires.
_Avoid_: Reset, new chat, clear

**Memory**:
What the coach keeps about the athlete between conversations. New conversation saves it.
_Avoid_: Profile, notes, context

**Language preference**:
The one choice, `Automatic` or a fixed language, that sets both the app's text and the coach's replies. A fixed language wins. Automatic uses the first supported language in the iPhone's preferred-languages list, or English when none is supported. The language picker is the only control. `ENDURAGENT_LANGUAGE` has no effect on iPhone, and message language never changes the result. This replaces message mirroring and the language override from B05.01 and B05.04 as an agreed difference.
_Avoid_: App language, reply language, coach language

### Calendar changes

**Workout review**:
The complete set of proposed calendar changes, shown as cards with totals and kept workouts and approved or canceled as one. It never saves a training plan.
_Avoid_: Proposal, preview, change set

**Kept workouts**:
Workouts on the affected dates that the review leaves unchanged, shown for context.
_Avoid_: Untouched workouts, context workouts

**Receipt**:
intervals.icu's answer that proves one change from a workout review was saved.
_Avoid_: Confirmation, result, success

**Unconfirmed change**:
A change sent to intervals.icu with no answer that says it was saved or refused, so it may or may not have been saved.
_Avoid_: Unknown write, uncertain change, pending change

**Check again**:
The action that reads the calendar to settle an unconfirmed change.
_Avoid_: Refresh, sync, reconcile

**Refreshed review**:
A workout review shown again because a workout in it changed on intervals.icu after it was first shown.
_Avoid_: Updated review, stale review, new proposal

**Workout review status**:
The section of every coach turn's prompt that names the workout review that waits, is being written or holds an unconfirmed change, or says none waits, and tells how the newest ended review ended, change by change. The coach trusts it over its own earlier replies.
_Avoid_: Pending state, review context

### Training plans

**Training plan**:
A plan for a goal, built by the coach from the athlete's experience, FTP, weekly volume and schedule. It holds phases, weekly hours and sessions per phase, power zones and FTP test weeks.
_Avoid_: Program, schedule, block, plan (alone)

**Plan draft**:
A training plan the coach built in the conversation that the athlete has not saved. It changes nothing on the calendar and nothing in the saved plan.
_Avoid_: Skeleton, proposal, preview

**Saved plan**:
The one training plan the athlete saved with a plan-save confirmation, exactly as the athlete confirmed it. The coach sees its name, goal and length in every turn and can read the whole plan when it needs it. It follows the athlete to their other iPhones. A newer save replaces it, and History search shows each replacement.
_Avoid_: Active plan, current plan, stored plan

**Phase**:
A run of weeks in a training plan with one focus, such as base building, threshold or taper.
_Avoid_: Block, mesocycle, period

**Taper**:
The last phase before a race. It cuts volume and keeps intensity.
_Avoid_: Peak, rest block, deload

**Sample week**:
One example week of sessions for a volume level and schedule. It is the same for every phase. It is never saved and never put on the calendar.
_Avoid_: Template week, week plan, schedule

**Feasibility check**:
The coach's check of whether an FTP or W/kg goal is realistic for the athlete's experience. It gives a realistic first step and how many plan cycles the full goal may take.
_Avoid_: Goal assessment, readiness, prediction

**Plan-save confirmation**:
The card that asks the athlete to save one exact training plan, with Save plan and Cancel. It shows the plan's name, goal, length and phases, and the saved plan it would replace. It is separate from a workout review. It appears when the coach's reply ends well, expires ten minutes after that, and a newer one replaces it. Saving it never changes the calendar.
_Avoid_: Proposal, plan approval, plan review

### The app and support

**Support**:
The Settings section with Feedback, Diagnostics and About.
_Avoid_: Help, Help and feedback, Info

**Version**:
The app's version and build number, such as "0.1.0 (3)", read from the installed app. About shows it.
_Avoid_: Release, build (alone), app version number

**App update**:
Installing a newer version from TestFlight or the App Store, which also show its notes. It keeps the conversation, memory, the saved plan, waiting workout reviews and plan-save confirmations, receipts, keys and the language preference, and never repeats a calendar change. The app never checks for updates or announces them.
_Avoid_: Upgrade (in athlete text), self-update, update notice, What's new

**About**:
The screen in Settings, under Support, that shows the app's name and version and links to the privacy policy. `/version` opens it.
_Avoid_: Info, app info, credits, licenses

**Feedback**:
A short note the athlete writes to the Enduragent authors, from Settings or with `/feedback`. It goes on its own, with no conversation, memory, training data or diagnostics. The app says it was received only when the feedback service confirms it, says it was not sent when it never left the phone or was refused, and says it was not confirmed when it left but no answer came. It keeps the note until it is received.
_Avoid_: Bug report, support request, ticket, message, report

**Diagnostics file**:
A file the athlete makes in Settings, under Support, and shares on purpose. It holds the version, the phone model and iOS version, whether Credits are ready, the connection state, the language preference, counts of what the app has saved, and the last 14 days of the app's problems and model usage, with no keys, no message text and no training data. Nothing leaves the phone until the athlete shares it.
_Avoid_: Logs, snapshot, export, debug dump, crash report

**Your data**:
The Settings section after Support. Its one row is Delete everything.
_Avoid_: Privacy, account, data management

**Delete everything**:
The athlete deletes their conversation, memory, saved plan, settings and keys from this iPhone and their iCloud, and their Credits record. Another device removes the synced records only when the app runs there, and keeps what it holds only on itself. Nothing on this iPhone or in iCloud is deleted until the Credits service confirms its part. When iCloud does not confirm, the iCloud copy is deleted the next time the athlete opens the app while this iPhone is online and signed in to iCloud. When the Credits service cannot confirm that this iPhone owns the Credits record, the athlete can delete everything else, and the Credits record stays on the service. A run cut off by a kill finishes at the next launch. Unused Credits are lost, bought ones included, and only Apple refunds a Credits purchase. intervals.icu data stays with the athlete.
_Avoid_: Delete account, reset, wipe, erase (in athlete text)
