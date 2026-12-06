# Add-exercise picker: build spec (approved by mu, 2026-12-06)

Replaces the current `ExercisePicker.swift` layout (two chip rows + thin list). Keep its public API (`init(preselected:onAdd:)`), search matching (`ExerciseInfo.matches`), custom-exercise creation, and multi-select. Visual rules: `design/dial-style.md`. Mockups: design canvas row "Add exercise picker" (frames PickRecent, PickBodyPart, PickBack, PickSearch, PickRecentDark), preview `design/picker-preview.png`.

## Why
You usually open this without a plan. So it opens on what you did recently, and repeating a workout is one tap. Browsing by body part comes second, and it has to be clean: no scrolling chip rows.

## Structure (one sheet, NavigationStack inside)

### Header (all states)
- Grabber, then a 56 pt row: title "Add exercise" (Funnel Display 32/600, -3% tracking) on the left, raised "Cancel" capsule on the right (34 high, 16 padding, Text 14/600). Inside a body part the title is the body part name + a count in sub 15 (e.g. "Back 42"), with a 44 pt round raised back button on the left.
- Search field = a **well** (recessed, capsule, 48 high, 16 side inset). Magnifier in sub, placeholder "Search 261 exercises" (use the real count), Text 17/500. While typing: accent caret, clear button (20 pt tick-colour circle with an ×).
- Below the search: a **two-segment well switch** "Recent | Body part" (well, 4 pt padding, selected segment = knob, 34 high, Text 15, 600 selected / 500 sub). Hidden while the search has text.

### 1. Recent (default)
- Sessions from the last ~30 days, newest first, up to 6 sessions. Skip sample/demo workouts if the user has real ones.
- Each session: header row outside the card (24 above, 10 below): workout name Display 20/600 + date sub 14 ("Yesterday", "Thu 3 Dec"), and a raised capsule "+ Add all N" on the right.
- Then one raised card (radius 24, 16 inset) with one row per exercise in that session, in session order.
- **"Add all N"** adds every exercise in that session to the workout right away and closes the sheet. Each exercise gets the same number of sets it had in that session, prefilled with that session's weight × reps (or reuse the live screen's existing "last time" prefill if it already does this). Also merge in anything already selected.
- If there's no history yet: show the Body part grid instead, plus a one-line sub note "Your recent workouts will show here."

### 2. Body part
- Caps label "BODY PART" on the left, "Last trained · exercises" (sub 13) on the right.
- **2-column grid**, gap 10, 16 inset. Tiles are raised, radius 22, 74 high, 16 padding. Name Display 19/600. Line 2 Text 13/500: last trained ("Yesterday", "4 days ago", "Not done yet") in sub on the left, exercise count in sub (tabular) on the right.
- Order: Chest, Back, Shoulders, Arms, Legs, Core, Full body, Cardio, Other. The last cell is a **well** tile "+ Create your own" (opens the create flow with an empty name field).
- Tapping a tile pushes the body-part list.

### 3. Body-part list (pushed)
- One **equipment filter**: a well with segments for only the equipment that exists in this body part, at most 5. Merge Smith machine → Machine, EZ bar/Trap bar → Barbell, Band/Kettlebell/Other → leave out of the filter (still listed under "All"). Nothing selected = all. Tap a segment to select (knob), tap again to clear. Text 13.5, 8 pt horizontal padding, segments spread evenly. No horizontal scrolling.
- Section "YOU'VE DONE": exercises in this body part that appear in history, most recent first, with last weight × reps and date.
- Then one section per equipment type (caps label + count on the right), A to Z inside each, each in its own raised card. Row line 2 = "Equipment · primary muscles" (capitalise the first muscle, e.g. "Barbell · Upper back, lats").

### 4. Search (when the field has text)
- The switch hides. Results are split into "YOU'VE DONE" (with last weight × reps · date) then "MORE MATCHES" (count on the right; line 2 = "Body part · Equipment").
- Ranking inside each: name prefix match, then word match, then alias match.
- If no exercise has that exact name or alias: a last card "+ Create “<query>”" (keep the existing create() behaviour; prefill body part if you're inside a body-part list).
- Keyboard: `.scrollDismissesKeyboard(.immediately)`.

## Row (shared everywhere)
- 66 high, 20 horizontal padding, 1 px ink-at-8% separators between rows inside the card (none above the first).
- Line 1: name, **Funnel Display 17/600**, -1% tracking, one line, truncate tail. (This fixes the "too thin" complaint: no regular-weight 17 pt system text any more.)
- Line 2: Text 14/500 sub, tabular figures, 5 pt below. Last-time values are in ink: "**140 kg × 5** · 3 sets" in Recent, "**70 kg × 8** · Yesterday" in other lists. Bodyweight = "BW × 10". Use the user's unit and `Lift.text(..., compact: true)` if it fits.
- Right: selection control in a 44 pt tap target. Unselected = 30 pt well circle (well fill + well shadow + 1.5 pt inner ring in tick colour, so it shows in dark mode). Selected = 30 pt circle filled with **ink**, check in background colour (#F6F5F1 light / #111215 dark), soft drop shadow. No accent here.
- The whole row toggles selection. Light haptic on toggle.

## Bottom
- Primary CTA, pinned, only shown when at least 1 exercise is selected: "Add 1 exercise" / "Add N exercises", 62 high capsule, 16 side inset, 26 from the bottom. A short gradient fade from transparent to the background colour behind it (about 28 pt) so rows slide under it cleanly. Animate in/out with a spring.
- Keep the list's bottom content inset tall enough that the last row clears the CTA.

## Data helpers needed (Store)
- `recentSessions(limit:)` → recent finished workouts, each with its exercises and their done sets.
- `lastPerformance(name) -> (topSet: SetEntry, date: Date, setCount: Int)?`. The best or last done set of the most recent session that has that exercise.
- `lastTrained(bodyPart) -> Date?` and `count(bodyPart)`.
- Relative dates: "Today", "Yesterday", "N days ago" up to 6, then "Thu 3 Dec" style (`Fmt.dayMonth`).

## Not changing
Accent colour stays off this screen (only the search caret). No outlined buttons. Remove the old `filterRow` chip rows and the "Exercises" title. Light and dark both follow the Dial tokens.

## Check before handing back
Run it in the simulator in light and dark: the Recent state with history, an empty-history state, Back with a filter on, a search for "row", and a long name such as "Chest-supported dumbbell row". Take screenshots into Tally/screenshots, then install on the phone.
