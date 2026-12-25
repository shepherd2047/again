# Data rules

The data steward reviews every PR that touches user data against this checklist. Data means
the models in `Models.swift`, anything persisted through `Store`, and anything derived from
`finished`. The owner's phone holds a real history of 673 workouts and 7,076 sets, imported
from Strong. Losing or corrupting it is the one bug we cannot ship.

Full audit, with the problem list and the record-index design:
https://claude.ai/artifact/6BDq8xL9sZz9Jp43Q9rJn9

## The rules

1. **Never write over a file you could not read.** If decoding fails, move the file aside under
   another name. If reading fails with an I/O error, or the file comes from a newer schema, go
   read-only: save nothing in that run.
2. **Every new field decodes without its key.** Make it `Optional`, or default it with
   `decodeIfPresent` (see the decoders in `Models.swift`). Remember that synthesised `Decodable`
   ignores property defaults. Never rename or remove an existing key or change its type. Enums
   need a fallback for raw values they don't know.
3. **Any change to what is written bumps `SaveFile.currentVersion`.** That includes a new key,
   even an optional one: an older build drops keys it doesn't know when it saves, so a newer
   version is what sends it read-only instead. Each bump needs a migration step in
   `SaveFile.decode`, an old-file fixture in `TallyTests/Fixtures`, and a round-trip test on
   `SyntheticHistory` (2+ years).
4. **Only `Store` writes the file.** It uses the coalesced save and flushes right after the
   moments that matter: a logged set, a finished workout, a delete. Views never write files.
5. **Values the user didn't change are never rewritten.** Store kg, metres and seconds, and
   convert only for display. Never persist a value that went through display formatting
   (`Fmt.number` rounds to 2 decimals).
6. **Records, e1RM and "last time" come from one place.** That place is the record index (the
   Lift and `RecordIndex` code, never a view), and volume always comes from
   `Lift.volume(_:_:)`. The e1RM rule is Epley on done sets of 1–10 reps, at most one record per
   exercise per workout.
7. **One way to identify an exercise.** Compare names through the shared key function, which is
   `ExerciseKey.of(name)` once the record index lands. Don't sprinkle ad-hoc `lowercased()`
   comparisons.
8. **Derived data is not recomputed per render.** Cache it keyed by a version counter, not by
   `count`, since an edit keeps the count. No sorting or full-history scans inside `body`.
9. **Deletes are confirmed or undoable.** An undo restores only what was deleted and never
   overwrites changes made since.
10. **A done set has its last field.** That field is reps or time, by log type. The live screen
    and the edit sheet apply the same rule.
11. **Foreign data is marked and idempotent.** Sample workouts carry `sample`. Imports carry a
    source marker and stable ids, show a preview before writing, and are de-duplicated. Clearing
    removes only marked data.
12. **Every data PR has unit tests** in `TallyTests` and passes `xcodebuild test` locally (GitHub
    CI is off). Times are stored as absolute `Date`s and grouped by day or week only when read.
    A scheme used to install on the phone never carries destructive flags such as `-noSeed`.

## Importing timestamps

A CSV timestamp without an offset does not say which instant it means. The app has no importer
yet. One that is added reads every timestamp through `CSVImportDateParser`, never a
`DateFormatter` or `Calendar.current`, and wires it in like this:

1. Parse with `CSVImportDateParser(sourceTimeZone: nil)` first. Rows that fail with
   `sourceTimeZoneRequired` mean the file needs a zone.
2. Ask the user which time zone the file was recorded in. The phone's zone may be offered as a
   suggestion, but the user has to confirm it before anything is read with it. The choice belongs
   to that one file: don't store it as a default for the next.
3. Make a new parser with that zone and build the preview from it. Show the zone in the preview,
   and rebuild the preview if the user changes it.
4. Show every row that fails, with its reason (`invalidDate`, `nonexistentLocalTime`,
   `ambiguousLocalTime`), and how many there are. Never guess an instant, fall back to now, or
   drop a row silently.

One zone per file is assumed. Rows recorded while travelling need an explicit offset in the file.

Rows without an offset are accepted from 1970 on, rows with `Z` or `±HH:mm` from 1583 on; earlier years are `invalidDate`.

## Review procedure

For a PR number from the coordinator:

1. Read only the PR's data operations against the rules above.
2. Reply **approve**, or list the blocking issues with file:line and the fix.
3. Post the same text with `gh pr review <n> --comment`. The steward never merges.

## Running the tests

```bash
xcodebuild test -project Tally.xcodeproj -scheme Tally \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro Max' -derivedDataPath build
```

Delete `build/` afterwards, because the disk is tight.
