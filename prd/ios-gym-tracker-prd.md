# iOS gym tracker PRD

Dec 11, 2026 · @sateesh

## Overview and goals

**App name: RepLock**, a native iOS app for planning and logging strength workouts. You control the active workout from the Lock Screen and Dynamic Island, the same way the Clock app shows a running timer. The app is offline-first, single-user and private. It is built in stages, and each stage is shippable on its own.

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
- Android, Apple Watch app, iPad-specific layouts or a web version.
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
| Programs (splits) | A named rotation of templates, such as Push / Pull / Legs or Upper / Lower. No programs are preloaded; you create your own. | P0 | 2 |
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
| Units and settings | kg (default) or lb, default rest, bar weight, plate inventory, haptics, sounds, keep screen awake. | P1 | 6 |
| Apple Health | Save each workout as a strength training HKWorkout with duration and energy if available. | P1 | 7 |
| Siri, Shortcuts, Action button, Control Center | "Start Push day", "Log set" and "Start rest timer" as App Intents; a Control Center control and Action button shortcut to start the next workout. | P1 | 7 |
| Home Screen widgets | Next workout, this week's streak, weekly volume. | P2 | 7 |
| Body metrics | Body weight log and optional measurements, charted. | P2 | 8 |
| Notes and photos | Notes per workout and per exercise, such as seat height. | P2 | 8 |
| Backup and sync | iCloud sync via CloudKit; CSV and JSON export and import. | P2 | 8 |
| Apple Watch companion | Not planned. If a Watch is paired, the Live Activity still appears in its Smart Stack automatically. | P2 | Later |

### Supporting features

These build on the core idea. Each one removes a tap, a calculation or a guess during a real session, and each fits into an existing stage without adding a new one.

| Feature | What it does | Priority | Stage |
| --- | --- | --- | --- |
| Repeat last workout | One tap on Today starts a copy of any past workout, with its weights as targets. | P0 | 3 |
| Sticky exercise notes | A note per exercise (seat height, grip, cable pin) shown at the top of that exercise every time you do it. | P0 | 3 |
| Idle auto-pause | If nothing is logged for 20 minutes, the workout pauses itself, and the app asks whether to resume or finish when you return. Stops 3-hour "workouts" from a forgotten Finish. | P1 | 3 |
| Up-next preview | The Lock Screen and the logger show the next exercise and its first target, so you can set up the next station during rest. | P0 | 4 |
| Weekly goal and streak | Set a target of workouts per week. Today shows progress ("2 of 4 this week") and a streak of weeks hit. | P1 | 5 |
| Muscle heat map | A front and back body map shaded by working sets per muscle this week, with a 10 to 20 sets guideline marker. Shows what you are neglecting. | P1 | 5 |
| Warm-up set generator | For a heavy compound lift, adds ramped warm-up sets automatically (for example bar x 10, 50% x 5, 70% x 3, 85% x 1), rounded to your plates. | P1 | 6 |
| Smart rest defaults | Rest suggested from the rep target: about 3 min for 1 to 5 reps, 2 min for 6 to 12, 1 min for 13+. Overridable per exercise. | P1 | 6 |
| 1RM and percentage calculator | Enter a set to see your estimated 1RM and a table of 50% to 95% loads. | P2 | 6 |
| Voice logging | "Hey Siri, log 8 reps at 60 kg in RepLock" logs the current set hands-free, using an App Intent with parameters. | P1 | 7 |
| Training-day reminders | Optional notification on the days you train, at your usual time, with a Start button that opens the next workout. | P2 | 7 |
| Automatic backups | A weekly JSON backup saved to the Files app (iCloud Drive or on device), keeping the last 8. | P1 | 8 |

## Lock Screen and Dynamic Island controls

The Clock app's timer overlay is a **Live Activity**. Third-party apps get the same thing through Apple's ActivityKit, shown on the Lock Screen, in the Dynamic Island, in StandBy, in the Apple Watch Smart Stack and in the Mac menu bar. Buttons inside it run **App Intents** (`LiveActivityIntent`), so you can tap them without unlocking the phone.

**Target device: iPhone 13, which has no Dynamic Island.** On it the Live Activity shows on the Lock Screen and in StandBy, and appears as a banner at the top of the screen when an update needs attention, such as rest ending. All controls live in the Lock Screen presentation, so nothing is lost. The Dynamic Island views are still built, because Apple requires every presentation and they appear on newer iPhones and in the simulator.

**What each presentation shows**

| Presentation | Content |
| --- | --- |
| Lock Screen (max about 160 pt tall) | Workout name and elapsed time. Current exercise, "Set 3 of 4", target "8 reps @ 60 kg". Rest countdown with a progress bar when resting. -1 / +1 rep buttons beside the rep count. Button row: Prev, Log set (primary), Next, Pause/Resume. While resting: -15 s, +15 s, Skip. |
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

**-1 rep / +1 rep:** change the reps of the current set before it is logged (for example 8 planned, 7 done), so Log set records what you actually did. Handled by an `AdjustRepsIntent`; the reps can't go below 0.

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

**No preloaded programs.** The app ships with the exercise library only. You build every template and program yourself, using any format: push/pull/legs, upper/lower, full body, single muscle or fully custom. To speed this up, a "pick muscles" helper suggests exercises for the muscles you choose, and any template can be duplicated.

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

- `RepLock` (app).
- `RepLockWidgets` (widget extension: Live Activity, later Home Screen widgets and Control Center control).
- `RepLockCore` (local Swift package: models, `WorkoutEngine`, progression math, formatters, intents shared by app and extension).
- `RepLockTests` (Swift Testing unit tests) and `RepLockUITests` (XCUITest).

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
- **Empty states that teach.** First launch walks you through building your first template instead of showing a blank screen.

## Testing and quality

"Bug free" is a target we earn with tests at every stage, not a claim. Each stage below ships only when its tests pass and its manual checks are done on a real iPhone.

| Layer | Tool | What it covers | Bar |
| --- | --- | --- | --- |
| Unit | Swift Testing | `WorkoutEngine` transitions, progression rules, e1RM and volume math, unit conversion, PR detection, plate calculator | 90%+ line coverage of `RepLockCore` |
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
| 1. Foundation | Project skeleton that builds and runs | Xcode project generated from a spec file (XcodeGen), app + widget extension + `RepLockCore` package, App Group, SwiftData container and schema v1, four empty tabs, settings store, GitHub Actions macOS CI that builds, tests and uploads to TestFlight, App Store Connect API key set up as repo secrets | App installs on your iPhone from TestFlight; CI is green |
| 2. Library and templates | Plan your training | Seeded exercise library, search and filters, custom exercises, template editor (sets, rep ranges, weight, rest, reorder), programs with rotation, "pick muscles" exercise suggestions | You can build your PPL split and it survives a relaunch |
| 3. Workout logger | Log a full session in the app | `WorkoutEngine`, active workout screen, set rows with prefill and steppers, set types and RPE, add/swap/reorder mid-workout, in-app rest timer, autosave and crash resume, finish summary, repeat last workout, sticky exercise notes, idle auto-pause | A full workout logs correctly; killing the app mid-workout loses nothing |
| 4. Lock Screen controls | The Clock-style overlay | Live Activity on Lock Screen, Dynamic Island, StandBy and Watch Smart Stack; Log set, -1/+1 rep, Next, Prev, Pause/Resume, +/-15 s, Skip intents; AlarmKit rest alert with notification fallback | Whole workout can be run from the Lock Screen with the phone locked |
| 5. History and progress | See what you did and how you are improving | History calendar and list, edit past workouts, last-time hints, PR detection and badges, Swift Charts for e1RM, volume and weekly sets per muscle, muscle heat map, weekly goal and streak | Charts and PRs match a hand-checked sample |
| 6. Smart training | Make the next session easier | Double progression suggestions and deloads, supersets and circuits, plate calculator, warm-up set generator, smart rest defaults, 1RM calculator, units and bar/plate settings, "update template from workout" | Suggestions follow the rules in unit tests |
| 7. System integration | Use it from anywhere on the phone | Apple Health export, Siri and Shortcuts intents, Action button and Control Center control, Home Screen widgets, voice logging, training-day reminders | Start a workout from Control Center; it appears in Health |
| 8. Polish and data safety | Ready for daily use for years | Body weight log, notes, CSV/JSON export and import, automatic weekly backups, optional iCloud sync, accessibility audit, performance pass, app icon, TestFlight build | Full test suite and manual checklist pass on device |

After stage 8, optional work: App Store submission.

## What building needs

There is no Mac, so every build runs on a cloud Mac (a GitHub Actions macOS runner) and reaches the iPhone through TestFlight. The target device is an **iPhone 13 on iOS 27.2.1**. That rules out installing from Xcode over a cable, and it relies on the paid Apple Developer Program membership, which you have. This is the fixed build path for every stage.

**You need**

| Item | Why | Status |
| --- | --- | --- |
| Apple Developer Program membership (USD 99 per year) | Signing certificates, App Store Connect and TestFlight. Without a Mac, TestFlight is the only reliable way to install a build. | Have it |
| App Store Connect API key | Lets the CI runner sign and upload builds without a Mac | Created once in App Store Connect, stored as GitHub repository secrets |
| TestFlight app on the iPhone | Installs each new build; builds stay installable for 90 days | Free from the App Store |
| iPhone 13, iOS 27.2.1 | Test device | Have it. Meets the iOS 26 minimum. |
| Private GitHub repository | Code, pull requests and the CI that builds the app | To be created at stage 1 |

**How each build session works without a Mac**

1. I write the stage's code and tests in the GitHub repo and open a pull request.
2. A GitHub Actions macOS runner with Xcode 27 builds the app and runs the unit and UI tests on an iOS simulator.
3. When the pull request is merged, the runner archives the app, signs it with the API key (automatic signing via `xcodebuild -allowProvisioningUpdates`, or fastlane match), and uploads it to TestFlight.
4. A few minutes later TestFlight on your iPhone offers the new build. You try it at the gym and tell me what to fix.

**Cost and limits of this setup.** GitHub bills macOS runner minutes at a higher rate than Linux, and private repositories only get a monthly allowance of free minutes; a build with tests takes roughly 10 to 20 minutes. Simulator screenshots from CI are attached to each pull request so you can see the UI before installing. Things a simulator can't show well, such as Lock Screen buttons while locked and the AlarmKit alert on silent, are checked on your iPhone through TestFlight.

## Risks and open questions

**Risks**

| Risk | Impact | Mitigation |
| --- | --- | --- |
| Live Activity buttons can only act on what the intent knows, and the Lock Screen can't take typed input | Logging non-planned reps from the Lock Screen isn't possible | Log set uses planned numbers; correct in the app. -1 / +1 rep buttons adjust the current set's reps before logging. |
| User disables Live Activities or denies AlarmKit | No Lock Screen overlay or loud rest alert | Detect and show a clear prompt to Settings; notification fallback. |
| The system may throttle frequent Live Activity updates | Lagging display | Update only on user actions; timers render themselves via `Text(timerInterval:)`. |
| SwiftData migration bugs | Data loss | Versioned schemas from stage 1, migration tests, export before every migration. |
| No Mac available | No local Xcode, simulator or cable install; slower fix-and-try loop | Build, test and sign on GitHub Actions macOS runners; install through TestFlight. |
| iOS API changes yearly | Broken features after a major update | No third-party dependencies; availability checks; retest each September. |

**Decisions made**

All open questions are answered: no Mac, so builds go through GitHub Actions and TestFlight; iPhone 13 on iOS 27.2.1; paid Apple Developer Program account; kg is the default unit; the Lock Screen gets -1 / +1 rep buttons; no Apple Watch app; the app is called RepLock; no workout programs are preloaded.
