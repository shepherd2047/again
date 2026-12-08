# Again design language v2: "Instrument" (proposal, awaiting approval)

The page is `index.html` (published: https://claude.ai/artifact/4Aia1zd5daVb9a3DnSde8y). The earlier flat proposal is kept as `v1-flat.html`; everything below this section describes v1 and is superseded.

**One material per role**
- Ground: bare dark background. Lists and text. No surface on rows.
- Plate: anodised metal (photo, 9-slice). The one thing being operated; at most one per screen.
- Window: sunken black floor in a polished round wire (computed per pixel, tilt-driven). Every readout: ruler, charts, calendar, stats, timers.
- Key: matte round or pill key. Cream = the chosen value only; dark = other options and minor actions.
- Glass: native Liquid Glass. Only controls floating over content: tab bar, bottom action bar, top-right more button.
- Object: photographs of real gym objects (plates), only inside the plate.
- Wire is the only edge: windows and the chosen key, 2 pt everywhere.

**One job per colour**: cream = text and "chosen"; vermilion = "now"; hot-metal gradient = the one primary action's lettering; amber = record.

**Motion**: things move only when the user moves them (tilt, drag, press). Running timers are the one exception.

**Open decisions for the user**: A primary button material (recommended: glass body + hot lettering), B dark only, C equipment without photos left empty, D list groups without plates.

The 12 places where the current prototype breaks these rules are listed in section 5 of the page.

---

# Again design language (proposal, 2026-12-07)

Status: **design only, awaiting independent design audit, then user approval.** No app code changed.
Published page (inventory, mockups next to current screenshots): https://claude.ai/artifact/4Aia1zd5daVb9a3DnSde8y
Source of that page: `index.html` here; current-state screenshots in `current/` (simulator, demo data, `main` at 80fda34).

If approved, this replaces the surface rules in `design/dial-style.md` (raised / well / knob, Metal.swift). It keeps Dial Warm's fonts, ink/sub colours, vermilion, cream primary button, the ruler/reps instrument and the plates drawing.

## Object model: six nouns

| Noun | What | Contains |
|---|---|---|
| Exercise | Library movement ("Squat", "CT leg press"): name, body part, equipment. Never dated. | — |
| Set | weight × reps (or reps/time/distance); planned or done; warm-up or working | — |
| Workout | One session on one day; live or done | Exercise blocks (exercise + its sets) |
| Template | A plan with no date; starting it makes a live workout | Exercise blocks with planned sets |
| Record | State of a done set that beat every earlier set of that exercise | — |
| Day | A date and how much was done on it | Workouts |

Exercise block = an exercise with its sets attached; the attachment is what tells it from a library exercise.

## Every concept (definition → one form)

The metal style is **replaced**, not simplified: no raised/well/knob/pressed metal. Three flat surfaces, four colour jobs, drawn glyphs. Tactility stays only in the current-set instrument (ruler, reps groove, plates drawing).

| Concept | What it is | Its one form |
|---|---|---|
| Workout | One training session on one day, live or done | Date stamp + filled pip grid card; live = vermilion clock stamp |
| Template | A saved, undated plan you start to make a workout | Hollow pip grid + play disc |
| Exercise | A library movement with body part and equipment | Equipment tile: filled with sets in a workout, hollow in the library |
| Set | One go at an exercise: weight for reps, planned or done | Numbered disc + value; hollow / ink / vermilion ring |
| Rep | One lift, start to finish | Number right of the ×; entered on the reps groove (cream knob) |
| Weight and unit | How heavy, in kg or lb from Settings | Number left of the ×, unit small grey after it, always; plates drawing on the current set only |
| Warm-up set | Lighter set before working sets, not counted | Small grey "W" disc, grey value, above working sets (**needs a new field**) |
| Working set | A set that counts for volume, est. max, records | Normal numbered disc, numbering from 1 |
| Superset (not in app) | Two exercises alternated | Reserved: shared card with a grey bracket, no new glyph |
| PR | Done set that beat every earlier set by est. max | Amber ▲ disc; amber pip; "▲ 3"; amber day bar |
| Last time | Previous result for this exercise, as a hint | Grey "last 105 kg × 5"; grey ring on the ruler |
| Change vs last time | Difference from last time | Ink "↑ 5 kg" + grey words; never amber/vermilion |
| Est. max | Estimated one-rep max from weight × reps | Grey "est. 123" at the row's right; big only on Progress |
| RPE | Felt effort 1–10 | Grey "@ 8.5" after the value |
| Volume | Sum of weight × reps over working sets | Grey meta text, never a stat box |
| Rest period | Pause after a set, counted down | Vermilion bar that empties + countdown, inline under its set |
| Interval (timed work) | Work measured in time (plank, a timer round) | Vermilion ring that fills; ink when done (round timer **would be new**) |
| Duration | How long a workout took | Grey "57 min"; live = clock in the stamp |
| Calendar day | A date and how much was done | Day bar (length = sets); grey dot if none; amber with record; today vermilion |
| Week goal | Workouts aimed for per week | Row of goal slots, filled as you train |
| Streak | Weeks in a row the goal was met | Run of small filled squares + count |
| Note | Your words on an exercise | Grey text under the name, led by a quotation mark; edited in a groove |
| Body part | Muscle group, for browsing | Grey label; as a filter, a groove choice |
| Charts | One exercise over time, or counts over weeks | Line (pips, peaks for records) or bars (day bars), on the ground, no grid |
| Tabs | The four places in the app | Line icon + label; active ink + vermilion dot; live dot on Workout |
| Live workout bar | The running workout seen from other tabs | The live workout card pinned above the tab bar |
| Screens/sheets/menus | Open = push, choose/create = sheet, actions = menu | Round back button; grab handle + Cancel; system menu |
| Undo | Take back a removal | Secondary capsule toast with ink "Undo", 5 s |

## Visual grammar

| Object | Glyph | Container | Type | States |
|---|---|---|---|---|
| Set | Set marker: 24 pt disc with set number; 8 pt pip in compact places | 48 pt row inside its exercise block | Display 19/600 tabular, always `105 kg × 5` (unit small, grey) | planned hollow ring · done ink disc · current vermilion ring · record amber disc with ▲ · warm-up small grey "W" |
| Exercise | Equipment tile 34 pt, radius 10: barbell, dumbbell, machine, cable, bodyweight, kettlebell (from library equipment field) | Block = one card per exercise; library = row with hollow tile, no sets | Sans 16.5/600 (never Display) | block: filled tile · library: hollow tile, grey icon |
| Workout | Date stamp (day number Display 23/700 over weekday 11/600, no box) + pip grid (row per exercise, pip per set) | List: one card per workout, 72 pt. Opened: screen = workout, blocks are the cards | Display 18/700 (34 when opened) | done: filled pips, amber for records · live: stamp = vermilion clock + dot |
| Template | Same pip grid, all hollow + play disc on the right, no date | One card, 72 pt | Display 18/700 | planned only; "Up next" is a label above its card |
| Record | Amber peak ▲ | none of its own; record lists are set rows led by the exercise tile | the set's numerals | — |
| Day | Day bar: 8 pt capsule, length = sets that day; grey 4 pt dot if none | week strip (upright), calendar (under the date), weeks chart | Sans 15/500 dates, 11/600 weekday letters | ink trained · amber with record · vermilion today · 45 % future |

Colour jobs (dark / light): ink #F7F3EC / #1A1715 = done, content · vermilion #FF4B2B / #E63B1C = now · amber #F2B441 / #A86B10 = record (new token `tallyRecord`) · cream #F6F0E6 (light: #2A2623) = the primary button and the selected value in a groove. Grey sub/faint = metadata and planned.

Surfaces (all flat): ground #121110 (light #F3EEE6) · card #1F1D1B (light #FFFFFF), radius 20, 1 pt top highlight white 5 %, no shadow · groove #0A0908 (light #E4DDD2), 1 pt dark top line + 1 pt light bottom line, **only for editable values** · step #2D2A27 (light #ECE6DC) for tiles and secondary buttons. Cards never nest. Read-only data (calendar, charts, stats) sits on the ground.

## Interaction grammar

| Kind | Look | Tap | Long-press | Swipe |
|---|---|---|---|---|
| Primary | Cream capsule 56 pt, Display 18/700 label naming the result; one per screen, bottom right | do it | — | — |
| Secondary | Step capsule, ink label; 44 pt, 56 pt in the bottom bar, 32 pt inline; 44 pt circle for icons | do it | — | — |
| Object (card/row) | the object's own form, no chevron | open | object menu (Repeat, Save as template, Edit, Delete) | left = Delete/Remove, only in editable lists |
| Editable value | in a groove; chosen value = cream knob | select / open pad or keyboard | — | drag along ruler/reps |
| Destructive | never a visible button: menus and row swipe only, system red, Undo toast or confirm | via menu | — | row swipe |

Pressed: 96 % scale + 8 % darker, 80 ms. Targets ≥ 44 pt. Bottom bar is always secondary left, primary right (Empty | Start Upper A, End | Log set 3, ··· | Repeat, Edit | Start).

## Render budget

Anything repeating in a list: 1–3 flat layers, **zero offscreen passes** (no `.shadow`, `.blur`, texture image, per-row `Canvas`). One soft shadow allowed only on the primary button and a knob (once per screen/control). Pip grids: one `Canvas` per card. Ruler: one `Canvas`.

`Metal.swift` today, per raised element: gradient fill + 3 stacked `.shadow` + tiled brushing image + Canvas sheen + 2 blurred inner shadows (oversized even-odd path) + ring, clipped (~9–10 layers, 4–5 offscreen passes). Wells add 4 inner shadows (3 blurred) + 2 lip copies. Verdict: remove `OuterShadows`, `InnerShadow`/blur, `MetalTexture`, `SheenView`, lips; replace `metalPressed` recipe swap with scale/opacity; keep gradients only on primary + knob. These are code-reading estimates; confirm with Instruments on the phone (History scroll, 15-set live workout) before and after.

## Open questions

1. Amber as a second accent for records (fallback: ink ▲, shape only).
2. Keep the Dashboard tab or fold it into Start/History/Progress (everything on it is now a reused form).
3. Flat cards drop the brushed-metal feel from lists; tactility stays in the instrument.
4. Light mode is specified by tokens only; mockups are dark.
5. Equipment icons need the equipment field filled for every exercise, including imported names.
