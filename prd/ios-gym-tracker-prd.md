# iOS gym tracker PRD

Dec 11, 2026 · @sateesh

## Overview and goals

Working name: **Liftboard**, a native iOS app for planning and logging strength workouts. You control the active workout from the Lock Screen and Dynamic Island, the same way the Clock app shows a running timer. The app is offline-first, single-user and private. It is built in stages, and each stage is shippable on its own.

**Goals**

- Logging a set takes no more than 2 taps from the Lock Screen and no more than 3 inside the app.
- Build any split (push/pull/legs, upper/lower, full body, single muscle, custom) as a reusable template.
- Record reps and weight for every set, and see last session's numbers while lifting.
- Show progress over time: estimated 1RM, volume, personal records.
- Feel like a first-party Apple app: SwiftUI, system fonts, haptics, Dark Mode, Dynamic Type, VoiceOver.
- Zero crashes in normal use. Data is never lost, even if the app is killed mid-workout.

**Non-goals for v1**

- Social feed, sharing or leaderboards.
- Accounts, sign-in or a backend server. Optional iCloud sync comes later.
- AI coaching or auto-generated programs. Simple rule-based progression suggestions are in scope.
- Android, iPad-specific layouts or a web version.
- Nutrition or calorie tracking.

## Core use cases

The main user is one person who lifts 3 to 6 days a week and follows a split. They want to plan once and then log fast, with the phone mostly locked in a pocket or on a bench.

1. **Plan a split.** Create a "Push / Pull / Legs" program with three templates. Each template lists exercises in order, with target sets, reps, weight and rest time.
2. **Start today's workout.** The home screen suggests the next template in the rotation. One tap starts it and puts a Live Activity on the Lock Screen and in the Dynamic Island.
3. **Lift with the phone locked.** After a set, wake the screen and tap **Log set** on the Lock Screen. The planned reps and weight are logged and the rest timer starts. When rest ends, the phone alerts, even on silent.
4. **Adjust on the fly.** In the app, change reps or weight for a set, add a set, swap an exercise, or reorder. A plate calculator shows what to load on the bar.
5. **Move through exercises.** Tap **Next** or **Prev** on the Lock Screen to change the current exercise without unlocking.
6. **Finish.** End the workout to see a summary: duration, total volume, sets, new personal records. The workout is saved to history and, if allowed, to Apple Health.
7. **Review progress.** Open an exercise to see every past session, a chart of estimated 1RM and volume, and PRs. The app suggests the next weight to try.
8. **Recover from interruptions.** If the app is killed or the phone restarts mid-workout, reopening it resumes exactly where you were.

## Feature set

P0 features make a usable gym log and ship in stages 1 to 4. P1 features make it better than the alternatives. P2 features are nice to have later. The "Stage" column points to the build plan below.

| Feature | What it does | Priority | Stage |
| --- | --- | --- | --- |
| Exercise library | About 150 built-in exercises with primary/secondary muscles, equipment and type (weight+reps, bodyweight, assisted, time, distance). Search and filter by muscle or equipment. Add custom exercises. | P0 | 2 |
| Templates | Ordered list of exercises with target sets, reps (or a rep range like 8 to 12), weight, rest seconds and notes. Duplicate, rename, reorder. | P0 | 2 |
| Programs (splits) | A named rotation of templates, such as Push / Pull / Legs or Upper / Lower. Starter programs included: PPL, Upper/Lower, Full Body, Bro split (one muscle a day). | P0 | 2 |
| Active workout logger | Per-set rows with weight and reps prefilled from the target or last session. Tick to complete. Add, delete or swap sets and exercises mid-workout. Start an empty workout too. | P0 | 3 |
| Set types | Warm-up, working, drop set, failure. Optional RPE (1 to 10) or RIR per set. Warm-ups excluded from PRs and volume. | P0 | 3 |
| Rest timer | Auto-starts after a set. Per-exercise default. +15 s / -15 s / skip. Alerts when done, even on silent. | P0 | 3 |
| Crash-safe autosave | Every change is saved immediately. A killed app resumes the workout on next launch. | P0 | 3 |
| Lock Screen and Dynamic Island controls | Live Activity with current exercise, set, target, rest countdown and buttons: Log set, Next, Prev, Pause/Resume, +15 s, Skip rest. | P0 | 4 |
| History | Calendar and list of past workouts. Open a workout to view or edit it. | P0 | 5 |
| Last-time and PR hints | While logging, show "Last time: 3 x 8 @ 60 kg" and the current best. | P0 | 5 |
| Progress charts | Per exercise: estimated 1RM, best set, total volume over time. Per muscle: weekly sets. | P1 | 5 |
| Personal records | Heaviest weight, best estimated 1RM, most reps at a weight, most volume. Celebrate a new PR with a haptic and badge. | P1 | 5 |
| Progression suggestions | Rule-based double progression: when all sets hit the top of the rep range, suggest +2.5 kg (upper) or +5 kg (lower) next time. Deload suggestion after repeated misses. | P1 | 6 |
| Supersets and circuits | Group two or more exercises. Next moves between them in order, and rest starts after the group. | P1 | 6 |
| Plate calculator | Shows plates per side for a target weight with your bar and plate inventory. | P1 | 6 |
| Units and settings | kg or lb, default rest, bar weight, plate inventory, haptics, sounds, keep screen awake. | P1 | 6 |
| Apple Health | Save each workout as a strength training HKWorkout with duration and energy if available. | P1 | 7 |
| Siri, Shortcuts, Action button, Control Center | "Start Push day", "Log set" and "Start rest timer" as App Intents; a Control Center control and Action button shortcut to start the next workout. | P1 | 7 |
| Home Screen widgets | Next workout, this week's streak, weekly volume. | P2 | 7 |
| Body metrics | Body weight log and optional measurements, charted. | P2 | 8 |
| Notes and photos | Notes per workout and per exercise, such as seat height. | P2 | 8 |
| Backup and sync | iCloud sync via CloudKit; CSV and JSON export and import. | P2 | 8 |
| Apple Watch companion | Log sets and see the rest timer from the wrist. Live Activities already appear in the Watch Smart Stack for free. | P2 | Later |

**Brainstormed extras worth considering later:** a muscle-group heat map of the week's training, a 1RM calculator, "repeat last workout" in one tap, a gym-bag checklist, auto-pause when the phone is idle for 20 minutes, and per-exercise video or form cue links.

## Lock Screen and Dynamic Island controls

The Clock app's timer overlay is a **Live Activity**. Third-party apps get the same thing through Apple's ActivityKit, shown on the Lock Screen, in the Dynamic Island, in StandBy, in the Apple Watch Smart Stack and in the Mac menu bar. Buttons inside it run **App Intents** (`LiveActivityIntent`), so you can tap them without unlocking the phone.

**What each presentation shows**

| Presentation | Content |
| --- | --- |
| Lock Screen (max about 160 pt tall) | Workout name and elapsed time. Current exercise, "Set 3 of 4", target "8 reps @ 60 kg". Rest countdown with a progress bar when resting. Button row: Prev, Log set (primary), Next, Pause/Resume. While resting: -15 s, +15 s, Skip. |
| Dynamic Island, compact | Leading: exercise icon or short name. Trailing: rest countdown when resting, otherwise set count "3/4". |
| Dynamic Island, minimal | A ring showing rest progress, or the set count. |
| Dynamic Island, expanded (long-press) | Same information and buttons as the Lock Screen, laid out in leading, trailing, center and bottom regions. |
| StandBy (phone on its side, charging) | Lock Screen layout scaled up, large rest timer: good for a phone propped on a bench. |
| Apple Watch Smart Stack and CarPlay (small family) | Exercise name, set count and rest countdown. Buttons do not run in CarPlay. |

**Lock Screen actions**

| Button | Effect |
| --- | --- |
| Log set | Marks the current set done with its planned reps and weight, starts the rest timer, and moves to the next set. Exact reps can be corrected later in the app. |
| Next / Prev | Moves to the next or previous exercise (or superset group). Does not log anything. |
| Pause / Resume | Pauses the workout clock and rest timer. |
| +15 s / -15 s / Skip | Adjusts or ends the current rest. |
| Tap anywhere else | Opens the app on the active workout screen via a deep link. |

All buttons are idempotent and carry the set ID they act on, so a double tap or a stale view never logs the wrong set.

**Platform rules that shape the design** (from Apple's [Live Activities documentation](https://developer.apple.com/documentation/activitykit/displaying-live-data-with-live-activities) and [WWDC26 session 223](https://developer.apple.com/videos/play/wwdc2026/223/))

- A Live Activity can run for up to 8 hours, then stays on the Lock Screen up to 4 more hours. That is plenty for a workout; the app ends it when the workout ends.
- Static plus dynamic data must fit in 4 KB. The state carries only what is shown: names, numbers and dates, never the whole workout.
- The Live Activity can't access the network and runs no timer code. The countdown uses SwiftUI `Text(timerInterval:)` and `ProgressView(timerInterval:)`, which the system ticks on its own, so no per-second updates are needed.
- The app must be in the foreground to start one, which is natural because you tap Start. Updates and the button intents run with the app in the background.
- People can turn Live Activities off in Settings. The app checks `areActivitiesEnabled` and shows a hint if they are off.
- Custom animations are ignored; the system animates text and symbol changes.
- iOS 27 adds a Dynamic Island in landscape with reduced width, so compact views must check `isDynamicIslandLimitedInWidth`.

**Rest timer alert.** A Live Activity cannot play a sound by itself. When rest ends, the app uses **AlarmKit** (iOS 26 and later), which alerts like the Clock timer and breaks through silent mode and Focus ([AlarmKit sample](https://developer.apple.com/documentation/alarmkit/scheduling-an-alarm-with-alarmkit)). It needs the `NSAlarmKitUsageDescription` permission. If the user declines, the app falls back to a time-sensitive local notification plus haptics.

**Keeping the app and the Lock Screen in sync.** One `WorkoutSessionController` in the app owns the state. Intents from the Lock Screen call into the same controller through a shared App Group container, save to SwiftData, then push the new state to the Live Activity. The app UI observes the same store, so both sides always agree.

## Templates, logging, history and progression

**Templates.** A template is an ordered list of exercise slots. Each slot has target sets, a rep target (fixed like 5, or a range like 8 to 12), a target weight (or "use last"), rest seconds, set type and a note. Slots can be grouped into a superset. Templates are edited with drag-to-reorder and swipe-to-delete.

**Starter content.** The app ships with these programs, all editable:

- **Push / Pull / Legs**: Push (bench, overhead press, incline dumbbell press, lateral raise, triceps pushdown), Pull (deadlift or row, pull-up, cable row, face pull, curl), Legs (squat, Romanian deadlift, leg press, leg curl, calf raise).
- **Upper / Lower**, 4 days.
- **Full Body**, 3 days.
- **Single muscle (bro split)**: Chest, Back, Shoulders, Arms, Legs.
- **Custom**: start blank, or build from "pick muscles" which suggests exercises for the chosen muscles.

**Programs.** A program is a rotation of templates. The app remembers where you are and suggests the next one. Optional weekday scheduling (Mon Push, Tue Pull...) can come later.

**Logging a set.** Each set row shows: set number and type, previous result ("60 x 8"), weight field, reps field, optional RPE, and a check button. Fields use a custom numeric keypad with +/- steppers (2.5 kg or 5 lb by default) so you rarely type. Checking a set saves it, plays a haptic, and starts rest. Weight is stored internally in kilograms as a decimal and converted for display, so switching units never loses precision.

**Starting from a template copies it.** A workout stores its own snapshot of exercises and targets. Editing the template later never changes past workouts, and editing a workout never changes the template, unless you choose "Update template with these changes" at the end.

**History.** A month calendar with dots on workout days, and a list grouped by week with name, duration, volume and PR count. Each workout can be edited or deleted (with undo).

**Progress math.**

- Estimated 1RM uses the Epley formula: e1RM = weight x (1 + reps / 30), for sets of 1 to 12 reps.
- Volume = sum of weight x reps over completed working sets (warm-ups excluded).
- PRs are tracked per exercise: max weight, max e1RM, max reps at each weight, max session volume.
- Double progression: if every working set reaches the top of the rep range, suggest the next weight step. If the bottom of the range is missed twice in a row, suggest holding the weight. After three misses, suggest a 10% deload.

## Data model

SwiftData models, stored in an App Group container so the app, widget extension and intents share one database. Every model has a `UUID id` and `createdAt` / `updatedAt` for future CloudKit sync, and all relationships are optional or have defaults, which CloudKit requires.

| Model | Key fields | Relationships |
| --- | --- | --- |
| Exercise | name, primaryMuscle, secondaryMuscles, equipment, kind (weightReps, bodyweight, assisted, duration, distance), defaultRestSeconds, isCustom, isArchived, notes | used by TemplateExercise and WorkoutExercise |
| Program | name, orderIndex of next template, isActive | has many Template (ordered) |
| Template | name, notes, colorTag, orderIndex | has many TemplateExercise (ordered) |
| TemplateExercise | orderIndex, supersetGroup, restSeconds, notes | one Exercise; has many TemplateSet |
| TemplateSet | orderIndex, setType, targetRepsMin, targetRepsMax, targetWeightKg, targetRPE |  |
| Workout | name, startedAt, endedAt, pausedDuration, state (active, paused, finished, discarded), notes, sourceTemplateId | has many WorkoutExercise (ordered) |
| WorkoutExercise | orderIndex, supersetGroup, restSeconds, notes | one Exercise; has many WorkoutSet |
| WorkoutSet | orderIndex, setType, weightKg, reps, durationSeconds, distanceMeters, rpe, isCompleted, completedAt, targetSnapshot |  |
| PersonalRecord | kind (maxWeight, maxE1RM, maxVolume, repsAtWeight), value, achievedAt | one Exercise, one WorkoutSet |
| BodyMetric | date, kind, value |  |
| Settings | unit, barWeightKg, plates, defaultRest, haptics, sounds, keepAwake | stored in UserDefaults (App Group), not SwiftData |

**Live Activity state** (`WorkoutActivityAttributes`, under 4 KB):

- Static: workoutId, workoutName, startedAt.
- Dynamic `ContentState`: currentExerciseName, exerciseIndex, exerciseCount, currentSetId, setIndex, setCount, targetReps, targetWeightKg, displayUnit, restEndsAt (optional date), restTotalSeconds, isPaused, pausedElapsed, nextExerciseName.

**Integrity rules.** Ordering uses an explicit `orderIndex` because SwiftData to-many relationships are unordered. At most one Workout can be active. Deleting an Exercise used in history archives it instead. A schema version is set from day one, with `VersionedSchema` and a `SchemaMigrationPlan` for every model change.

## Architecture and tech choices

Pure Apple stack, no third-party dependencies in v1. Fewer dependencies means fewer surprises at each iOS update.

| Area | Choice | Why |
| --- | --- | --- |
| Language | Swift 6 with strict concurrency on | Data races become compile errors. |
| UI | SwiftUI, `NavigationStack`, `TabView` | Native look, Dynamic Type and Dark Mode for free. |
| State | `@Observable` view models and services, injected through the environment | Simple and testable; no external architecture framework. |
| Persistence | SwiftData in an App Group container | Shared by app, widget extension and intents; CloudKit-ready. |
| Lock Screen | ActivityKit + WidgetKit extension + App Intents (`LiveActivityIntent`) | The only supported way to get interactive Lock Screen controls. |
| Rest alert | AlarmKit, with UserNotifications as fallback | Alerts through silent mode like the Clock app. |
| Charts | Swift Charts | Native, accessible charts. |
| Health | HealthKit (`HKWorkoutBuilder`) | Saves workouts to Apple Health. |
| Haptics | SwiftUI `sensoryFeedback` | One-line haptics on set complete and PR. |
| Minimum iOS | iOS 26 | Needed for AlarmKit; also covers the latest Live Activity APIs. iOS 27 features are used behind availability checks. |

**Targets**

- `Liftboard` (app).
- `LiftboardWidgets` (widget extension: Live Activity, later Home Screen widgets and Control Center control).
- `LiftboardCore` (local Swift package: models, `WorkoutEngine`, progression math, formatters, intents shared by app and extension).
- `LiftboardTests` (Swift Testing unit tests) and `LiftboardUITests` (XCUITest).

**Key components**

- `WorkoutEngine` (pure Swift, no UI): the state machine for an active workout. Actions: start, logSet, editSet, next, prev, pause, resume, adjustRest, skipRest, finish, discard. Every action returns the new state; easy to unit test.
- `WorkoutSessionController` (`@MainActor`, `@Observable`): wraps the engine, saves to SwiftData after every action, and calls `LiveActivityService` and `RestTimerService`.
- `LiveActivityService`: start, update and end the Live Activity; on launch, reconnects to or ends any orphaned activity.
- `RestTimerService`: schedules and cancels the AlarmKit countdown, or the notification fallback.
- Intents (`LogSetIntent`, `NextExerciseIntent`, `PrevExerciseIntent`, `TogglePauseIntent`, `AdjustRestIntent`, `SkipRestIntent`, `StartWorkoutIntent`): thin wrappers that call `WorkoutSessionController`.
- Repositories for exercises, templates and history, so views never build SwiftData queries by hand beyond `@Query` for lists.

&#91;embedded content: how a Lock Screen tap flows through the app\]

A tap on the Lock Screen and a tap in the app run the same code path, so the two can never disagree about which set is current.

**App structure.** Four tabs: **Today** (next workout, start button, active workout banner), **Templates** (programs and templates), **History** (calendar and list), **Progress** (exercise charts, PRs, body weight). Settings is a sheet from Today. The active workout is a full-screen cover that can be minimised to a bar, like Apple Music's mini player.

## Design and UX principles

- **Gym-proof touch targets.** Primary buttons at least 56 pt tall during a workout; sweaty thumbs miss small targets. The Log set button is the largest thing on screen.
- **Prefill everything.** Weight and reps come from the target or last session, so most sets are one tap.
- **Glanceable from 1 metre.** The active workout and rest timer use large, bold, monospaced digits. The screen stays awake during a workout (setting).
- **Never lose data.** Autosave on every change. Destructive actions (discard workout, delete template) ask once, and deletes offer undo.
- **Native first.** SF Pro and SF Symbols, system colours with one accent colour, standard sheets, swipe actions, context menus and the Liquid Glass look of current iOS. No custom navigation patterns.
- **Feedback.** Light haptic on set complete, success haptic and a badge on a PR, a distinct haptic when rest ends.
- **Accessible.** Dynamic Type up to the largest accessibility sizes without truncating numbers, VoiceOver labels on every control including the Live Activity, Reduce Motion respected, colour never the only signal.
- **Empty states that teach.** First launch offers "Pick a starter program" or "Build your own" instead of a blank screen.

## Testing and quality

"Bug free" is a target we earn with tests at every stage, not a claim. Each stage below ships only when its tests pass and its manual checks are done on a real iPhone.

| Layer | Tool | What it covers | Bar |
| --- | --- | --- | --- |
| Unit | Swift Testing | `WorkoutEngine` transitions, progression rules, e1RM and volume math, unit conversion, PR detection, plate calculator | 90%+ line coverage of `LiftboardCore` |
| Persistence | Swift Testing with in-memory SwiftData | Create, edit, delete, ordering, template snapshot rules, migrations | Every model and migration |
| Intents | Swift Testing | Each `LiveActivityIntent` changes state correctly, is idempotent, and ignores a stale set ID | Every intent |
| UI | XCUITest | Create template, start workout, log sets, finish, see history; launch with a seeded active workout and resume | One test per core use case |
| Snapshot | Xcode previews for every screen and Live Activity presentation, in light, dark and largest Dynamic Type | Visual review per stage | All screens |
| Manual on device | Checklist per stage | Live Activity buttons while locked, rest alarm on silent, kill app mid-workout and reopen, StandBy, airplane mode | Pass before stage is done |
| Static checks | Swift 6 strict concurrency, SwiftLint (optional), zero warnings |  | Zero warnings |

**Edge cases to test explicitly:** tapping Log set twice fast; Next on the last exercise; Prev on the first; a workout running past midnight; changing units mid-workout; Live Activities disabled in Settings; AlarmKit permission denied; two days without opening the app while a workout is active (auto-finish prompt); device time zone change; deleting an exercise used in history.

**Release checks:** TestFlight build on your phone for at least one real gym session before calling a stage done. Xcode Organizer crash reports reviewed each stage.

## Build plan by stage

Eight stages, each sized for one build session and each ending in an app you can install and use. Stages 1 to 4 give a working gym log with Lock Screen controls. To start a stage, say "build stage N".

| Stage | Goal | Delivers | Done when |
| --- | --- | --- | --- |
| 1. Foundation | Project skeleton that builds and runs | Xcode project generated from a spec file (XcodeGen), app + widget extension + `LiftboardCore` package, App Group, SwiftData container and schema v1, four empty tabs, settings store, CI that builds and runs tests on a macOS runner | App launches on your iPhone; CI is green |
| 2. Library and templates | Plan your training | Seeded exercise library, search and filters, custom exercises, template editor (sets, rep ranges, weight, rest, reorder), programs with rotation, starter programs (PPL, Upper/Lower, Full Body, bro split) | You can build your PPL split and it survives a relaunch |
| 3. Workout logger | Log a full session in the app | `WorkoutEngine`, active workout screen, set rows with prefill and steppers, set types and RPE, add/swap/reorder mid-workout, in-app rest timer, autosave and crash resume, finish summary | A full workout logs correctly; killing the app mid-workout loses nothing |
| 4. Lock Screen controls | The Clock-style overlay | Live Activity on Lock Screen, Dynamic Island, StandBy and Watch Smart Stack; Log set, Next, Prev, Pause/Resume, +/-15 s, Skip intents; AlarmKit rest alert with notification fallback | Whole workout can be run from the Lock Screen with the phone locked |
| 5. History and progress | See what you did and how you are improving | History calendar and list, edit past workouts, last-time hints, PR detection and badges, Swift Charts for e1RM, volume and weekly sets per muscle | Charts and PRs match a hand-checked sample |
| 6. Smart training | Make the next session easier | Double progression suggestions and deloads, supersets and circuits, plate calculator, units and bar/plate settings, "update template from workout" | Suggestions follow the rules in unit tests |
| 7. System integration | Use it from anywhere on the phone | Apple Health export, Siri and Shortcuts intents, Action button and Control Center control, Home Screen widgets | Start a workout from Control Center; it appears in Health |
| 8. Polish and data safety | Ready for daily use for years | Body weight log, notes, CSV/JSON export and import, optional iCloud sync, accessibility audit, performance pass, app icon, TestFlight build | Full test suite and manual checklist pass on device |

After stage 8, optional work: an Apple Watch app and App Store submission.

## What building needs

The code can be written in this project's cloud environment, but an iOS app can only be compiled, signed and installed with Xcode on a Mac. Installing software in the cloud environment does not change that, because it runs Linux.

**You need**

| Item | Why | Notes |
| --- | --- | --- |
| A Mac with the current Xcode (Xcode 27) | Compile, run the simulator, sign and install on your phone | Free from the Mac App Store. Apple requires the iOS 27 SDK for App Store uploads from April 2027 ([Apple news](https://9to5mac.com/2026/09/10/apple-now-accepting-app-store-submissions-built-for-ios-27-macos-27-more/)). |
| An iPhone on iOS 26 or later, ideally with a Dynamic Island | Lock Screen, Dynamic Island and AlarmKit can only be fully tested on a real device | The simulator shows Live Activities but not real gym use. |
| Apple Developer Program membership (recommended) | Install builds that don't expire, use TestFlight, and enable capabilities such as iCloud sync | USD 99 per year. A free Apple ID can install on your own phone, but those builds expire after 7 days and some capabilities are paid-only; see Apple's [capability list](https://developer.apple.com/help/account/reference/supported-capabilities-ios/). |
| A GitHub repository | Where each stage's code lands, reviewed as a pull request | Private repo in your account; I can create it when we start stage 1. |

**How each build session will work**

1. I write the stage's code and tests in the GitHub repo and open a pull request.
2. A GitHub Actions macOS runner builds the app and runs the unit tests on a simulator, so the code is checked before it reaches you. (Private repos use paid Actions minutes beyond the free allowance, and macOS minutes count extra.)
3. You pull the branch on your Mac, open the project in Xcode, choose your iPhone and press Run. Alternatively, connect your Mac to this project and I can run `xcodebuild` and the tests there for you.
4. You try it at the gym and tell me what to fix; fixes go into the same stage before we move on.

## Risks and open questions

**Risks**

| Risk | Impact | Mitigation |
| --- | --- | --- |
| Live Activity buttons can only act on what the intent knows, and the Lock Screen can't take typed input | Logging non-planned reps from the Lock Screen isn't possible | Log set uses planned numbers; correct in the app. Optional "-1 rep" / "+1 rep" buttons can be tested in stage 4. |
| User disables Live Activities or denies AlarmKit | No Lock Screen overlay or loud rest alert | Detect and show a clear prompt to Settings; notification fallback. |
| The system may throttle frequent Live Activity updates | Lagging display | Update only on user actions; timers render themselves via `Text(timerInterval:)`. |
| SwiftData migration bugs | Data loss | Versioned schemas from stage 1, migration tests, export before every migration. |
| No Mac available | Nothing can be installed | Must be resolved before stage 1 ships to a phone. |
| iOS API changes yearly | Broken features after a major update | No third-party dependencies; availability checks; retest each September. |

**Open questions for you**

- [ ] Do you have a Mac with Xcode, and which iPhone model and iOS version do you use?
- [ ] Free Apple ID or paid Apple Developer Program?
- [ ] kg or lb by default?
- [ ] Is "Liftboard" fine as a working name?
- [ ] Should Log set on the Lock Screen also offer -1 / +1 rep buttons, or keep the row minimal?
- [ ] Is an Apple Watch app something you want soon, or later?
- [ ] Any exercises or a current program you want preloaded exactly?
