# Tally: handoff notes

Native SwiftUI iPhone workout logger. Xcode project: `Tally/Tally.xcodeproj` (scheme `Tally`, iOS 17+, Swift 5, no third-party dependencies). The project uses a file-system-synchronised group, so any new `.swift` file in `Tally/Tally/` is compiled automatically.

Status on 2026-12-06: **BUILD SUCCEEDED** for the iPhone 17 simulator (Xcode 27.2). Step 1 is done. Step 2 is mostly done, with one layout bug. Steps 3 to 7 are still to do; History, Progress, workout detail and Settings are stubs.

---

## (a) What is built today, file by file (`Tally/Tally/`)

| File | State | Contents |
|---|---|---|
| `TallyApp.swift` | done (step 1) | `RootView` is the app shell. It keeps all three tabs alive (opacity switching) so each tab keeps its scroll position and navigation. `TallyTabBar` is a custom tab bar on the bone background with a top hairline: selected tab ink, others muted, and a red dot on Workout while a workout is live. The bar hides while the number pad is open. Appearance (Automatic/Light/Dark) is applied as a window-level `overrideUserInterfaceStyle`, so sheets follow and Automatic reverts at once. |
| `Theme.swift` | done (earlier) | Colours (`Color.tallyBackground`, `tallyInk`, `tallyOnInk`, `tallyMuted`, `tallyHairline`, `tallyCard`, `tallyField`, `tallyPad`, `tallyKey`, `tallyAccent`, `tallyTick`), `Font.num`, plus older `card()` and `PrimaryButtonStyle` (legacy; prefer Components). |
| `Components.swift` | done | Shared Focus parts: `ScreenTitle` (44pt heavy, tracking −1.2), `Hairline`, `SectionLabel` (13pt bold uppercase muted), `PillLabel` (capsule pill), `BigButton` (66pt, 22pt radius, `.accent` or `.ink` fill), `QuietButton`, `StatBlock` (32pt heavy rounded number over 13pt muted label), `CapsuleSegments` (capsule segmented control), `BackLink` (accent-red back link for pushed screens with the nav bar hidden), and a `UINavigationController` extension that keeps swipe-back working with the bar hidden. |
| `Models.swift` | done | `SetEntry`, `ExerciseEntry`, `Workout`, `WeightUnit`. `Settings` now holds `unit`, `restSeconds`, `lastTime` (`LastTimeMode.any / .sameName`) and `appearance` (`.system/.light/.dark`), and decodes older files without the new keys. `Template {id, name, items:[TemplateItem{exerciseName, sets}]}` with `summary` ("3 × Squat, 3 × …"). `BodyPart`, `Equipment`, `ExerciseInfo`. `Lift.e1RM` and `Lift.volume`. `Fmt` (number, clock, elapsed, duration, `grouped` → "5,610", `dayMonth` → "4 Dec"). |
| `Library.swift` | done | Built-in list of 48 generic lifts with body part and equipment, written from scratch. |
| `Store.swift` | done | `@Observable` store persisted to `Application Support/tally.json`: `finished`, `active`, `settings`, `templates`, `customExercises`, plus non-persisted `summary`, `selectedExerciseID` and `tab: AppTab`. Old files load fine (`decodeIfPresent`). `exportFile()` writes pretty JSON to a temp file for the share sheet. `lastSets(for:)` follows `settings.lastTime` (same-named workouts only, if set). New: `addExercises([String])`, `begin(name:items:)`, `start(Template)`, `repeatWorkout(Workout)` (all switch to the Workout tab). Also the live-workout logic and number-pad handling from before. |
| `StoreHistory.swift` | done | `HistoryStats` (PR set ids per workout, exercise usage counts and last dates), cached and rebuilt when `finished` changes. `ExerciseSession` (bestE1RM, heaviest, volume, bestReps). `Calendar.mondayFirst`. Queries: `historyNewestFirst`, `workout(id)`, `prSetIDs`, `prCount`, `thisWeekCount`, `weeklyCounts(n)`, `usageCount`, `lastDone`, `allExercises` (most used first), `info(name)`, `trainedExercises`, `sessions(name)`. Mutations: `deleteWorkout`, `updateFinished`, `saveTemplate(from:)`, `upsertTemplate`, `addCustomExercise`. DEBUG `seed()`: 18 finished workouts over six weeks (Push/Pull/Leg rotating, weights creeping up, Pull-up as bodyweight reps, a few notes and RPEs; 3 fall in the current Monday-start week) plus three templates. `demoArguments`. |
| `StartView.swift` | step 2, one bug | Workout tab with nothing in progress. Muted date line and a gear button (opens `SettingsSheet`), title "Ready when you are", a TEMPLATES section (tap to start; swipe for Delete/Edit; context menu Start/Edit/Delete), a "New template" row, a RECENT section (last 3 workouts, tap pushes `WorkoutDetailView`, "Repeat" capsule), and a pinned "Start an empty workout" button. **Bug:** the pinned button sits partly under the tab bar (see `screenshots/step2-start.png`). The `.safeAreaInset` on the `List` inside the `NavigationStack` is not lifted above the root's tab-bar inset. Possible fixes: move the button's `safeAreaInset` outside the `NavigationStack`, or have `RootView` pass the tab-bar height down and pad by it. |
| `TemplateEditor.swift` | step 2, done | `TemplateDraft` and `TemplateEditor` sheet: Cancel, title "New template" / "Edit template", name field, exercise rows with remove and a −/+ set stepper ("3 sets"), "Add exercises" (opens `ExercisePicker`), and a pinned "Save template" button (disabled while the name is empty). Not yet checked in a screenshot. |
| `ExercisePicker.swift` | step 4 UI written, not yet wired or checked | Title "Exercises", a capsule search field, two horizontal filter-pill rows (body part, equipment; one per row, tap again to clear), and hairline rows (name 17pt, muted line "Legs · Barbell · last 4 Dec", round check at right). Multi-select, "Create '<name>'" with the current filters as tags, and a pinned "Add N exercises" button. Takes `preselected:` and `onAdd:`. Used by `TemplateEditor` already; **not yet** used by the live workout's "+ Add" pill. |
| `WorkoutView.swift` | done (earlier) | Live "Focus" workout screen. Its "+ Add" still opens the old `AddExerciseSheet`. `demoSetup()` reacts only to `-demoLogged/-demoRest/-demoPad`. |
| `NumberPad.swift`, `RestTimer.swift` | done (earlier) | Custom number pad; rest timer with a local notification. |
| `Sheets.swift` | done (earlier) | Old `AddExerciseSheet` (replace in step 4) and `SummarySheet` (after Finish). |
| `HistoryView.swift` | **stub** | Title only. Step 3. |
| `WorkoutDetailView.swift` | **stub** | `WorkoutDetailView(workoutID:backTitle:)`, which shows only a back link. Step 3. |
| `ProgressTab.swift` | **stub** | Title only (named `ProgressTab` to avoid clashing with SwiftUI's `ProgressView`). Step 5. |
| `SettingsSheet.swift` | **stub** | Title only. Step 6. |

### DEBUG launch arguments
- `-demoData`: reset everything to the seeded demo data on every launch (deterministic screenshots).
- `-noSeed`: delete the saved file and start empty (empty-state check).
- With no saved file and no flag, DEBUG seeds once; Release never seeds.
- `-tab workout|dashboard|history|progress`: open on that tab.
- `-appearance light|dark|system`: force the appearance.
- `-name <text>`, `-goal 1…7`: set the Dashboard greeting name and weekly workout goal.
- `-demoLogged`, `-demoRest`, `-demoPad`: create a live "Leg day" if none, log two squat sets, then optionally start the rest timer or open the pad.
- `-settings`: open the Settings sheet from the Start screen.
- `-templateEditor`: open the first template in the editor.
- Still to add as needed: e.g. `-detail` (push the newest workout) and `-exercises` (open the picker with two preselected).

### Screenshots
`Tally/screenshots/`: `focus-*.png` (earlier live screen), `step1-shell.png`, `step1-live-with-tabs.png`, `step2-start.png`.

---

## (b) Where I stopped
I was in step 2 (Start screen). The code compiles and renders. Left over:
- the pinned-button-under-tab-bar bug above;
- the template editor has not been checked in a screenshot.

Step 4's picker UI is already written (see above), but it is not wired to the live workout yet.

---

## (c) Remaining steps (full brief)

**Step 2. Start screen** (Workout tab, no active workout): title "Ready when you are" (44pt heavy, two lines allowed); a big primary button "Start an empty workout"; a "Templates" section listing saved templates as hairline rows (name bold 17pt, muted line "3 × Squat, 3 × Romanian deadlift, ..."), tap to start a workout from it (sets empty, prefilled as placeholders from last time), swipe to delete, plus a quiet "New template" row that opens a simple editor (name, add/remove exercises, sets count per exercise); a "Recent" section with the last three workouts and a "Repeat" capsule on each. Add Template {id, name, items:[{exerciseName, sets:Int}]} to the model and store. *(Built; fix the bug in (b).)*

**Step 3. History tab.** Top: title "History", muted line "19 workouts · 3 this week". Then a compact month calendar: month name (17pt bold) with < > buttons, a 7-column grid Monday first with tiny weekday letters, day numbers in 12pt rounded; days with a workout are 24pt ink-filled circles with white numerals, today gets an accent-red ring; tapping a trained day opens that workout. Below, the list of workouts newest first, grouped by month when scrolling past the current one; each row 64pt with a bottom hairline: at left the day number in 26pt heavy rounded over a tiny muted weekday ("Sun"); then the workout name (17pt bold) over a muted 14pt line "52 min · 5,610 kg · 9 sets"; at right "2 PRs" in accent red 13pt bold when the workout set records; a faint chevron. Empty state when there are no workouts.
Workout detail (push): accent-red back link; title = workout name (44pt heavy); muted line "Sunday 6 December · 1:02 PM"; a row of three stats with 32pt heavy rounded numbers over muted 13pt labels: minutes, kg lifted (or lb), new PRs; then each exercise: name (17pt bold), optional note in muted italic, and one 30pt hairline row per set: set number (muted), "95 kg × 8" (rounded semibold 17pt), a small outlined accent "PR" tag on the set that set a record, optional "RPE 8", and at the right "est. max 120" in muted 13pt. Pinned at the bottom: ink-filled primary button "Repeat this workout" and under it quiet text buttons "Save as template", "Edit" (lets you change weights/reps/name of a past workout), and "Delete" in accent red with confirmation.
*Helpers already in the store:* `historyNewestFirst`, `thisWeekCount`, `prSetIDs`, `prCount`, `repeatWorkout`, `saveTemplate(from:)`, `updateFinished`, `deleteWorkout`. Use `BackLink`, `StatBlock`, `BigButton(fill: .ink)`, `QuietButton`. Use `NavigationStack(path:)` with `UUID` destinations and `.toolbar(.hidden, for: .navigationBar)`. If a workout is already live when "Repeat" is tapped, ask before replacing it.

**Step 4. Exercise library.** Replace the simple add-exercise sheet with a proper picker used from the live workout's "+ Add" pill and from the template editor: title "Exercises", a search field, two horizontally scrolling rows of filter capsules (body part: Chest, Back, Shoulders, Arms, Legs, Core; equipment: Barbell, Dumbbell, Machine, Cable, Bodyweight; one selectable per row, tap again to clear), then hairline rows: name (17pt), muted 13pt line "Legs · Barbell · last 4 Dec", and a round check at the right; multi-select, with a pinned primary button "Add 2 exercises". Typing a name that does not exist offers "Create '<name>'" which adds a custom exercise (optionally with the currently selected body part and equipment). Ship your own built-in list of about 45 common generic lifts with body part and equipment; write the list yourself. Most-used exercises sort first.
*To finish:* in `WorkoutView` change `.sheet(isPresented: $showAddExercise) { AddExerciseSheet() }` to `ExercisePicker { store.addExercises($0) }`, delete `AddExerciseSheet` from `Sheets.swift`, and add a debug flag to screenshot it.

**Step 5. Progress tab.** Title "Progress". An exercise chooser as a horizontally scrolling pill strip (most-used first, same pill style as the live screen). For the selected exercise: three stats (32pt heavy rounded): estimated 1-rep max (best ever), heaviest weight, sessions. A line chart built with Swift Charts: accent-red line with small points and the best point emphasised, light hairline gridlines, muted axis labels, with a three-way capsule segmented control above it: "Est. max", "Heaviest", "Volume". Bodyweight-only exercises (no weights logged) chart best reps instead. Under it "Recent sessions": hairline rows with the date at left and the sets at right in rounded type ("95×8  95×8  95×7"). Then a section "Workouts per week": 12 slim bars for the last 12 weeks (Monday-start), current week in accent, with muted labels "12 weeks ago" and "This week · 3". Empty state before any workouts exist.
*Helpers:* `trainedExercises`, `sessions(name)` (`ExerciseSession.bestE1RM/heaviest/volume/bestReps`), `weeklyCounts(12)`, `CapsuleSegments`.

**Step 6. Settings** (sheet from the gear): weight unit kg/lb; rest timer Off / 1:00 / 1:30 / 2:00 / 3:00 (`restSeconds` 0/60/90/120/180); "Last time shows" Any workout / Same-named workout (`settings.lastTime`, which already drives `lastSets`); appearance Automatic / Light / Dark (`settings.appearance`, already applied in `RootView`); and "Export all workouts", which shares a JSON file via the share sheet (`ShareLink(item: store.exportFile()!)`). All persisted in the store (already persisted via `settings`).

**Step 7. Sample data and verification.** In DEBUG, when the store is empty (or with launch argument -demoData), seed about 18 finished workouts over the past six weeks (Push day / Pull day / Leg day rotating, weights creeping up) so History and Progress have content *(done)*; keep -demoLogged/-demoRest/-demoPad and add -tab history|progress and whatever else is needed to reach each screen. Build for the iPhone 17 simulator with xcodebuild until BUILD SUCCEEDED with no errors, launch, and save screenshots to Tally/screenshots/: start.png, history.png, history-detail.png, exercises.png, progress.png, settings.png, plus history-dark.png. Look at each screenshot and fix obvious layout problems (clipped text, overlaps, things under the tab bar). Run once from a clean install with `-noSeed` and confirm the empty states render.

---

## (d) Focus design rules
- **Colours:** bone background `#F2F0EA` (dark `#121314`); ink `#141516` (dark `#ECECEA`); muted `#5E6167`; hairlines `#DCD9D0`; accent red `#D63A22`; done green `#1B7448`. Use the `Color.tally*` names in `Theme.swift`. Support dark mode.
- **Type:** system font for text. Use the rounded design with heavy weights for all numbers (`.monospacedDigit()`). Screen titles are 44pt heavy with tight tracking (−1.2). Row titles are 17pt bold, secondary lines 14pt muted.
- **Layout:** no cards and no tables. Use hairline-separated rows, capsule pills, and 20pt side margins. Where a screen has a main action, use one big 22pt-radius primary button (66pt tall) pinned at the bottom. Quiet muted text buttons go under it.

## (e) Definitions
- Estimated 1-rep max = weight × (1 + reps/30); just the weight when reps == 1 (`Lift.e1RM`).
- PR for an exercise in a workout = its best estimated max in that workout beats the best in all earlier workouts. The first time an exercise appears does not count (`HistoryStats`).
- Volume = sum of weight × reps over done sets (`Lift.volume`).

## (f) Ground rules from the owner
- Original app: do not copy any existing app's name, branding, screens or exercise data.
- When the owner asks, design each screen as a mockup first.
- Ask before `git init`, creating a repository, or pushing. (Nothing in Tally/ is under git yet.)
- Work only inside `Tally/`. No system-wide installs, no sign-ins, no third-party dependencies.

## (g) Approved mockups
Design canvas (Focus live-workout frames and History frames): https://claude.ai/artifact/MUN4w41pYeficVPHyrKKmi

## (h) Build and run

Simulator, from the `Tally/` folder:
```bash
xcodebuild -project Tally.xcodeproj -scheme Tally -destination 'platform=iOS Simulator,name=iPhone 17' -derivedDataPath build build
```
```bash
xcrun simctl install booted build/Build/Products/Debug-iphonesimulator/Tally.app
```
```bash
xcrun simctl launch --terminate-running-process booted "$(/usr/libexec/PlistBuddy -c 'Print CFBundleIdentifier' build/Build/Products/Debug-iphonesimulator/Tally.app/Info.plist)" -demoData -tab history
```
```bash
xcrun simctl io booted screenshot screenshots/history.png
```
Or open `Tally.xcodeproj` in Xcode, pick an iPhone 17 simulator and press Run. Add launch arguments under Product › Scheme › Edit Scheme › Run › Arguments.

On the owner's iPhone with a free Apple ID:
1. Xcode › Settings › Accounts: add the Apple ID (the owner does this; it creates a "Personal Team").
2. Select the Tally target › Signing & Capabilities: tick "Automatically manage signing", choose the Personal Team, and change the bundle identifier to something unique if Xcode complains (e.g. `com.<yourname>.tally`).
3. Connect the iPhone by cable (or the same Wi‑Fi after the first pairing), unlock it, trust the computer, and turn on Developer Mode (Settings › Privacy & Security › Developer Mode; the phone restarts).
4. Choose the iPhone as the run destination and press Run.
5. The first time, on the phone, go to Settings › General › VPN & Device Management, trust the developer certificate, then open Tally.
6. Free-account builds expire after 7 days: just Run from Xcode again to refresh them.

---

## Update 2026-12-06 (evening): all steps built

- Steps 2 to 7 are done and BUILD SUCCEEDED on the iPhone 17 simulator.
- `RootView` now stacks content above the tab bar in a `VStack` (no safe-area inset), which fixed the pinned button under the tab bar on every screen.
- `HistoryView.swift`: title, count line, Monday-first `MonthCalendar` (tap a trained day to open it, swipe or arrows to change month), month-grouped `HistoryRow` list, empty state.
- `WorkoutDetailView.swift`: stats, sets with PR tags / RPE / est. max, pinned Repeat (asks before replacing a live workout), Save as template, Edit (`WorkoutEditSheet`: name, weight, reps, remove sets), Delete with confirmation.
- `ProgressTab.swift`: exercise pills, stats, Swift Charts `TrendChart` with Est. max / Heaviest / Volume (bodyweight lifts chart best reps), recent sessions, 12-week bars, empty state.
- `SettingsSheet.swift`: unit, rest timer, last-time mode, appearance, JSON export via `ShareLink`.
- `ExercisePicker` is used by the live workout's "+ Add"; `AddExerciseSheet` is deleted.
- New DEBUG flags: `-detail` (History pushes the newest workout), `-exercises` (live picker with two preselected; use with `-demoLogged`), `-exercise <name>` (Progress selects it). `-noSeed` now honours `-tab`.
- Screenshots in `screenshots/`: start, template-editor, exercises, history, history-detail, history-dark, progress, progress-bodyweight, settings, live, empty-start, empty-history, empty-progress.
- A visual restyle is being designed in a separate thread. Colours and type live in `Theme.swift` and the shared parts in `Components.swift`, so the new style can be dropped in there.

## Update 2026-12-06: CSV import

- `CSVImport.swift` (Foundation only): RFC 4180 parser, column lookup by header name, exercise-name matching to the library (`ExerciseMatcher`, with an override table for names worded differently), custom exercises for the rest with a log type inferred from the data, stable workout ids, and duplicate detection (a workout starting in the same minute as an existing non-sample one is skipped).
- `ImportSheet.swift`: `Store.planImport` / `Store.applyImport` and the review sheet (counts, date range, weight and distance unit, name mapping, remove-sample-data switch). Opened from Settings › Your data › Import workouts.
- `Workout.imported` (optional Bool) marks imported workouts. "Rest Timer" rows are skipped. The export has no unit column, so the sheet asks (defaults to lb); applying also sets Settings › Unit.
