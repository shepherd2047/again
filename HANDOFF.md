# Again: project handoff

Read this first, then `docs/data-rules.md` (how workouts are stored) and `design/everyday/implementation.md` (every screen).

## What this is

**Again** is the owner's own iPhone workout tracker: log sets fast, see history and progress. It is an original app with its own name, design, text and exercise data; that must stay true.

- Native SwiftUI, iOS 18, Swift 5, no third-party dependencies.
- The bundle id keeps its original value on purpose: a new one would be a new app to iOS, without the workouts on the phone. Changing it needs the owner's decision and a migration plan.
- The repository is **public**. Never commit workout exports, backups, screenshots of real history, email addresses or signing files. Set your git address to GitHub's noreply address before the first commit.

## Layout

```
Again.xcodeproj/   scheme "Again"; any .swift file added to Again/ is compiled automatically
Again/             the app
AgainTests/        unit tests and old save files that must keep opening
design/everyday/   the current design, "Everyday": implementation.md is the build spec, boards/ the pages
docs/              data-rules.md
scripts/           cloud build helpers (the cloud build is switched off)
```

`Theme.swift` holds colours and type; `Components.swift` and `Surfaces.swift` the shared parts; `Store*.swift` and `SaveFile.swift` the data and saving; `RecordIndex.swift` the records.

## Working on it

- Development branch: `claude/everyday-app`. Who does what is agreed on issue #71.
- Build: `xcodebuild -project Again.xcodeproj -scheme Again -destination 'generic/platform=iOS Simulator' build`.
- Install on the iPhone from the Mac only. Free signing expires after 7 days; run it again from Xcode. Never delete the app to fix a signing problem: that deletes the workouts.
- Never install a build older than the one on the phone: an older build does not know the newer save file.
- The save file is now `again.json` (`Again/LegacyNames.swift` carries the old one over at launch). Never install an older build after this one: it does not know `again.json` and would open empty. Export a copy from the iPhone before the first install.
- Debug launch arguments (search the code for `-demo`): `-demoData`, `-noSeed`, `-atlas <page>`, `-tab workout|history|progress`, `-appearance light|dark|system`, `-window 320x568`. To see failures: `-failSaves <n>`, `-failWrites <n>`, `-failReads <n>`, `-corruptFile`, `-newerFile`, `-damagedWorkouts <n>`, `-damagedTemplates <n>`, `-damagedExercises <n>`, `-damagedLive`.
- A run with any such argument uses its own save file (`Application Support/Demo/`), so it never touches the real workouts. A first launch without arguments starts empty, in Debug too.
- `Settings` and custom exercises keep damaged values and write them back. Whoever adds editing of a custom exercise must clear its `raw` there.

## Still open

The dark-mode look is being redesigned; wait for the owner's choice before changing dark colours.
