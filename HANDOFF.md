# Again: project handoff (6 December 2026, updated 7 December)

Read this first. It is the single summary of where the project stands, written when work moved from several cloud threads to one local session. Older file-by-file build notes are in `docs/code-notes-2026-12-06.md` (partly out of date).

## 1. What this is

**Again** is the owner's own minimal iPhone workout tracker: log sets fast during a workout, see history and progress. It is an original app, with its own name, design, text and exercise data. Another tracker was used only as a feature reference; nothing is copied from it, and that must stay true.

- Native **SwiftUI**, iOS 18 target, Swift 5, no third-party dependencies.
- The app was first called **Tally** and renamed to Again on 6 December. Only the display name and in-app text changed. The Xcode project, scheme, source folder, colour names (`tallyAccent`…) and saved data file are **still named Tally**, and the bundle id is unchanged on purpose so the data on the phone survives. Do not rename these without a migration plan.
- The repository is **public**. Never commit workout exports, backups, screenshots of real history, email addresses or signing files. All screenshots in the repo use demo data.

## 2. Layout

```
Tally.xcodeproj/          Xcode project (scheme "Tally", file-system-synchronised group:
                          any .swift file added to Tally/ is compiled automatically)
Tally/                    all app sources
  TallyApp.swift          app shell, three tabs, custom tab bar
  Theme.swift             colours and fonts (the one place the visual style lives)
  Fonts/                  Funnel Display and Funnel Sans (variable TTFs, OFL licences)
  Components.swift        shared UI parts
  Models.swift, Store.swift, StoreHistory.swift   data model, persistence (one JSON file), stats
  WorkoutView.swift, NumberPad.swift, RestTimer.swift   live workout
  LoadGraphics.swift      the load drawing beside the hero value, one per exercise type
  ExercisePicker.swift, PickerData.swift, Library.swift, exercises.json   exercise picker and library
  StartView.swift, TemplateEditor.swift            start screen and templates
  HistoryView.swift, WorkoutDetailView.swift, ProgressTab.swift, SettingsSheet.swift
  SampleData.swift        sample workouts the user can add/remove in Settings
design/                   style rules, previews, mockup generators (see section 4)
screenshots/              simulator screenshots (demo data)
scripts/                  ci-screenshots.sh (screenshot names and launch arguments), ci-build-filter.sh
.github/workflows/build.yml   cloud build (see section 6)
docs/code-notes-2026-12-06.md   older file-by-file notes and DEBUG launch arguments
```

DEBUG launch arguments for deterministic screenshots (details in the code notes): `-demoData`, `-noSeed`, `-tab workout|history|progress`, `-appearance light|dark|system`, `-demoLogged`, `-demoRest`, `-demoPad`, `-demoExercise "<library name>"` (run the live demo on that exercise), `-demoAdd "A,B"`, `-demoUnit kg|lb`, `-exercises`, `-detail`, `-settings`, `-templateEditor`.

## 3. What is built and running on the phone

- **Live workout** in the "Focus" layout: one set at a time, an exercise rail on top (cards with set progress and a "Next" marker), weight on a draggable ruler, reps on a horizontal picker, logged sets as chips, custom number pad, full-screen rest timer with a local notification.
- **Load drawings** beside the hero value for every exercise type (`LoadGraphics.swift`): barbell plates, dumbbell, weight stack with pin (machine, cable, assisted), kettlebell, dip belt, rep ticks, time ring, distance track. Each shows last time's value as a ghost or mark that stays readable when today's value passes it; kg and lb.
- **Add-exercise picker** (redesigned): opens on Recent grouped by session with "Add all", a Recent / Body part switch, body-part grid, ranked search. Spec: `design/add-exercise-picker-spec.md`.
- **Exercise library**: 261 exercises in `Tally/exercises.json`, original text, no third-party data.
- **Start screen and templates**, **History** (month calendar, list, workout detail with PR tags, repeat, save as template), **Progress** (per-exercise chart: est. max, heaviest, volume), **Settings** (unit, rest timer, last-time source, appearance, JSON export, sample data).
- Renamed to Again.
- The owner's real workout history was imported onto the phone with a one-off import. A backup of the phone's earlier data is kept on the Mac, outside the repo.

## 4. Design

**Approved style: "Dial Warm".** The rules are in `design/dial-style.md`; read its first section (W1 to W4), which overrides the older "Dial" colours below it.

- Previews: `design/dial-warm-preview.png` (live workout, rest, light) and `design/dial-warm-screens-preview.png` (start, history, progress, settings; dark and light). Older: `design/dial-preview.png`, `design/dial-screens-preview.png`.
- Mockup source with exact values: `design/mockups/` (see its README; `gen4.py` and `gen5.py` are Dial Warm).
- Design canvas with every round: https://claude.ai/artifact/MUN4w41pYeficVPHyrKKmi (rows "Dial Warm" and "Dial Warm: other screens" are current).

The idea: the screen is a physical instrument. Values are read off dials in recessed wells, things you press are raised, one accent colour is used rarely. Dial Warm adds warm charcoal and cream neutrals, a flat vermilion accent, a cream primary button, and a barbell-plates drawing beside the weight ("25 + 10 + 2.5 per side").

**The owner's taste, learned the hard way:**
- Rejected as ugly or generic: flat outlined layouts, palette swaps of one layout, a white-card "refined" look, editorial serif, dark with thin type and gold, mono grid.
- The first Dial (cool graphite, lime accent) was accepted, then on the phone felt **too cold and not like a fitness app**.
- A sporty version (condensed italic capitals, orange glow, bolt icons, banner) was **too tacky**.
- Dial Warm sits between the two and got "OK". So: restrained, tactile, warm, one clear gym cue, no sport clichés.
- They give short verdicts. Show one direction at a time, rendered, not a menu of styles. Settle one screen before spreading a change to the others.

**State in code:** Dial Warm **is applied**: `Theme.swift` holds the W1 colours and surfaces, and the live workout follows W3. Funnel Display / Funnel Sans **are bundled** in `Tally/Fonts` (OFL) and registered at first use in `Theme.swift`, with SF Pro as the fallback. The load drawings exist for all exercise types. Not done from W3: bar weight is fixed (20 kg / 45 lb), as are the dumbbell handle and the stack's plate step; they are marked TODO in `LoadGraphics.swift`.

## 5. Open work

1. **PR #1, in-app CSV importer** (`claude/project-thread-31vz40`): Settings > Your data > Import workouts (`CSVImport.swift`, `ImportSheet.swift`). It was written without a compiler and has **never been built**; it predates the cloud build and needs a rebase. The one-off import done on the Mac used a fuller exercise-name map than the one in this PR; fold that map in. Duplicate rule: skip a workout that starts in the same minute as an existing non-sample one. It also edits the old `HANDOFF.md`; on conflict keep this file and move its few lines into the code notes.
2. **Settings for the load drawings**: bar weight, dumbbell handle weight, stack plate step (all fixed today).
3. **Module split** into Swift packages per feature, so parallel sessions do not collide: planned, not in this repository yet. The Mac may hold unpushed work on it; check there before starting again.
4. Small known items: exercise illustrations were offered and never decided; the importer needs a pass in lb as well as kg; weights logged in kg and shown in lb are not rounded (231.49 lb).

## 6. Build and install

- **Build**: Xcode on the Mac (the project was made with Xcode 26/27; project format 77 needs Xcode 16 or newer, in practice use the newest). Scheme `Tally`, any recent iPhone simulator. Command line: `xcodebuild -project Tally.xcodeproj -scheme Tally -destination 'generic/platform=iOS Simulator' build`.
- **Install on the iPhone**: only from the Mac. Signing uses a free Personal Team, so the app **expires after 7 days** and must be re-installed from Xcode; that keeps the data as long as the **bundle id stays the same**. The phone needs Developer Mode on, and can be installed over Wi-Fi once paired.
- **Cloud build** (`.github/workflows/build.yml`, on pull requests, pushes to `main`, and on demand): two jobs start together on GitHub-hosted Macs. **Compile** reports the build result in about a minute; **Screenshots** boots a simulator meanwhile, installs the app Compile built and uploads a `screenshots` artifact (5 to 12 minutes for the full set). On demand, pick the screens with the `shots` input: `gh workflow run build.yml --ref <branch> -f shots="live-dark rest-dark"` (`all`, or `none` for compile only). Names: `scripts/ci-screenshots.sh names`; any screen also takes `-lb`, then `-light` or `-dark`. Download with `gh run download <run id> -n screenshots`.
- **From a Windows PC**: you can edit the Swift code and use git, but there is no Swift/SwiftUI toolchain for iOS there, so nothing can be compiled or previewed locally. Push a branch and open a pull request; the cloud build compiles it and produces screenshots to look at. Getting it onto the phone still means pulling on the Mac.
- Because the repository is public, runs on GitHub's standard hosted runners should not count against paid minutes; confirm on the account's billing page.

## 7. Suggested next steps, in order

1. Get the owner's OK on the phone for the live workout with the load drawings (pull on the Mac and install).
2. Rebase PR #1 on main, let the cloud build compile it, fix errors, fold in the fuller name map, merge.
3. Check the remaining screens against W4 in the cloud screenshots and settle them one at a time.
4. Module split, once the look has settled.

**Working tips**
- For parallel sessions use one git worktree and branch per session, and keep them on separate files where possible (`Theme.swift` and `Models.swift` are the usual collision points).
- On the Mac, share one DerivedData folder between worktrees or builds get slow and disk fills up.
- Report after each step instead of at the end; long silent runs were the main frustration.
- Batch feedback and changes: one screen, one round, then move on.

## 8. Status (7 December)

- `main`: app as described in section 3, Dial Warm applied, fonts bundled, load drawings for all exercise types, cloud build in two jobs.
- PR #1 (CSV importer): open, never compiled.
- Other open pull requests: see `gh pr list`.
