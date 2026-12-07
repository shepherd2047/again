# Tally / Again style: "Dial Warm" (approved by mu, 2026-12-06 3:37 PM)

**Read this section first. It supersedes the fonts-weights, colours and a few components of the original "Dial" spec below. Everything not mentioned here (three surface depths, metrics, ruler, wells, tab bar, other screens) stays as written below.**

Why: on the phone the lime-on-graphite Dial felt cold and did not read as a fitness app; a sporty orange/italic version was rejected as tacky. Dial Warm keeps Dial's restraint, warms the neutrals and adds one clear gym cue (the plates).

References: canvas rows "Dial Warm" and "Dial Warm: other screens" at https://claude.ai/artifact/MUN4w41pYeficVPHyrKKmi. Previews: `dial-warm-preview.png` (log, rest, log light) and `dial-warm-screens-preview.png` (start, history, progress, settings; dark and light). Exact values: `design/mockups/gen4.py` (palettes `W` dark, `L` light; live screens) and `design/mockups/gen5.py`.

## W1. Colour (replaces section 2)

| Token | Dark | Light |
|---|---|---|
| ink | #F7F3EC | #1A1715 |
| sub | #A59F96 | #6B655E |
| accent | #FF4B2B (vermilion) | #E63B1C |
| background | radial from top centre #2B2723 → #151312 (55%) → #0E0D0C | #FFFFFF → #F6F1E8 (55%) → #EEE8DD |
| tick minor / major | ink 30% / 72% | ink 30% / 72% |
| well fill | #080707 → #141211 | #DED6C9 → #EAE3D8 |
| raised fill | #2B2825 → #1D1B19 | #FFFFFF → #F8F7F4 |
| knob fill | cream #FFFCF6 → #DED6CA, text #151312 | #FFFFFF → #F3F2EE, text ink |
| primary CTA | cream #FFFDF8 → #E4DCCF, label #151312, neutral dark shadow (no coloured glow) | #3A3531 → #151210, label #FBF7F0 |
| hero numeral gradient | #FFFFFF (25%) → #CFC7BB | #3D3833 → #14110F (70%) |

Accent is flat and rare: active-exercise dot, needle + notch, current-set ring, "REST" label and lit rest ticks, the up-arrow and "PR" tag, today's bar/ring, the latest chart point, the tab-bar dot. Glow, where used, is at most 8 pt blur at 50% (needle, dots); never on text or buttons. The primary button is never accent-coloured. No lime anywhere.

## W2. Type changes

Same fonts (Funnel Display / Funnel Sans, upright, never italic, no all-caps titles). Titles and hero numerals go to weight 700; exercise title 44 pt, tracking -3.5%; hero weight 124 pt, tracking -5%, left-aligned; rest countdown 148 pt; CTA label 20 pt / 700; selected rep 27 pt / 700 in dark text on the cream knob.

## W3. Live workout changes

- Hero row is two columns: left = weight numeral with "kg" on the baseline; right = barbell graphic with caption.
- **Barbell graphic** (about 150 × 100 pt): side view of one sleeve of the bar. Steel shaft fading in from the left, shoulder, sleeve, then the plates for one side in loading order, then a steel collar. Plate heights/widths scale with weight (25 kg: 22 × 98; 10 kg: 16 × 66; 2.5 kg: 9 × 38). Colours follow standard plate colours: 25 red, 20 blue, 15 yellow, 10 green, 5 white, 2.5 and smaller light steel (dark steel in light mode); each plate has a left-to-right gradient and a thin highlight stripe; soft drop shadow under the whole graphic. Caption below in sub 12: "25 + 10 + 2.5 per side". It recomputes as the ruler moves (bar weight from Settings, default 20 kg; lb mode uses lb plates). Hide it for exercises that are not barbell lifts.
- Under the numeral, when the weight beats last time: small accent up-arrow + "2.5 kg" (ink 14/600) + "more than last time" (sub 14/500). When equal or lower, show "Last time 92.5 × 8" in sub instead. The last-time ring on the ruler stays.
- Exercise rail (replaces the plain text tabs): every exercise is a card 58 high, corner 18, name in text 15/600 (truncates at 200 pt) over a progress line of set pips (8 × 4 capsules, up to 8 sets) and "2/3" in sub 12/600; "Done" with a check when all sets are logged. The current exercise is a cream knob with the accent dot; the others are raised with ink names (never faint). The exercise to go to next carries "Next" (12/700): among exercises under way with sets left, the one furthest behind, else the next in order, so supersets and circuits read A → B → A. A raised "+" card ends the rail; the rail scrolls sideways when it overflows.
- Set chips are 38 high, text 15/600. A set that set a record shows a small "PR" (accent, 12/700) instead of the check.
- "REPS" label row carries the "Note" and "RPE" text buttons on the right; the separate info row above the CTA is gone. CTA reads "Log set 3".
- Rest: after a record, one quiet line under the chips: accent up-arrow + "New best" (ink 15/600) + "95 × 8 beats 92.5 × 8" (sub). No banner. Countdown left-aligned, "REST" (accent caps 12/700) and "of 1:30" stacked at the right on its baseline. Tick tape 2.5 pt wide ticks. Adjust buttons 50 high. Secondary CTA "Skip rest" (raised).

## W4. Other screens

Identical layouts to section 7, recoloured with W1: cream knobs for trained days and selected segments (dark text) in dark mode, cream primary CTA, vermilion for today / PR dots / latest chart point.

---

# Original "Dial" spec (2026-12-06, still valid except where Dial Warm above overrides it)

Reference mockups: design canvas https://claude.ai/artifact/MUN4w41pYeficVPHyrKKmi (row "Dial": DialLog, DialRest, DialLogLight, DialRestLight). Rendered preview: `design/dial-preview.png`. Exact HTML/CSS source of the mockups: `design/mockups/gen.py` (all values below come from it).

The idea: the screen is a physical instrument. Values are read off dials that sit in recessed wells; things you press are raised. One accent colour, used only for "live" things.

## 1. Fonts

- Display (titles, big numerals, CTA labels, rep numbers): **Funnel Display**, weight 600 (500 for unselected rep numbers).
- Text (everything else): **Funnel Sans**, 500 default, 600 for emphasis.
- Both are Google Fonts under the OFL. Bundle the variable TTFs in the app (Info.plist `UIAppFonts`). If bundling fails, fall back to SF Pro Display / SF Pro Text with the same weights. Never SF Rounded.
- Numbers in running text use tabular figures (`.monospacedDigit()`).

| Role | Font | Size | Weight | Tracking |
|---|---|---|---|---|
| Hero numeral (weight) | Display | 112 | 600 | -4% |
| Hero countdown (rest) | Display | 128 | 600 | -4% |
| Screen/exercise title | Display | 40 | 600 | -3% |
| CTA label | Display | 19 | 600 | -1% |
| Selected rep in knob | Display | 26 | 600 | 0 |
| Other reps | Display | 19 | 500 | 0 |
| Workout name in header | Display | 17 | 600 | -1% |
| Body, tabs | Text | 15 | 500 (600 active) | 0 |
| Secondary, chips, small buttons | Text | 14 | 500 | 0 |
| Unit next to hero ("kg") | Text | 17 | 500 | 0 |
| Caps label ("REPS", "REST") | Text | 12 | 600 | +8%, uppercase |
| Ruler labels | Text | 12 | 500 | 0 |

## 2. Colour

| Token | Dark | Light |
|---|---|---|
| ink (primary text) | #F4F3EF | #141517 |
| sub (secondary text) | #9A9CA3 | #63656B |
| accent | #D6F34A (lime) | #E0470B (orange-red) |
| background | radial gradient from top centre: #22252B → #111215 (55%) → #0B0C0E | #FFFFFF → #F4F2ED (55%) → #ECEAE4 |
| tick minor / major | ink at 30% / 70% | ink at 30% / 70% |
| well fill (recessed) | vertical #060607 → #101114 | vertical #DDDAD3 → #E9E7E1 |
| raised fill | vertical #24272C → #191B1F | vertical #FFFFFF → #F8F7F4 |
| knob fill | vertical #3B3F46 → #23262B | vertical #FFFFFF → #F3F2EE |
| CTA fill | vertical #E6FA78 → #CBE83C, label #12140A | vertical #34373C → #111214, label #F6F5F1 |
| hero numeral fill | vertical gradient #FFFFFF (25%) → #A9AAA6 | #3A3C41 → #0E0F11 (70%) |

Accent rules: only for the active-exercise dot, the dial needle and its notch, the current-set chip ring, the "REST" label and lit timer ticks, and (dark only) the primary CTA. No green ticks, no red buttons, no other hues. Checkmarks use `sub`.

Background also carries a very fine monochrome noise overlay (dark: 10% overlay blend; light: 5% multiply). Optional in code; skip it if it costs performance.

## 3. Surfaces (the three depths)

1. **Well (recessed)**: holds dials and read-only tracks. Well fill + inner shadow (dark: black 85%, y 2, blur 8; light: warm black 22%, y 2, blur 6) + 1 px inner hairline (white 3.5% dark / black 5% light) + 1 px highlight on the bottom outer edge (white 7% dark / white 90% light). Radius 24 for the ruler, full capsule for the reps track.
2. **Raised**: chips, small buttons, secondary CTA. Raised fill + 1 px top inner highlight (white 9% dark / white 100% light) + drop shadows (dark: black 50% y1 blur2, black 25% y6 blur16; light: warm black 8% y1 blur2, 6% y6 blur16, plus 1 px outline black 5%).
3. **Knob**: the selected value inside a well. Knob fill + top highlight (white 18% dark) + shadows (dark: black 60% y2 blur4, black 50% y8 blur18; light: 14% and 14%).

Primary CTA: CTA fill, top inner highlight (white 60% dark / 22% light), dark version also a 2 px darker inner bottom edge and a lime glow underneath (accent 20%, y 12, blur 32).

No outlined (stroked) buttons anywhere. The only stroke is the 1.5 px accent ring on the current-set chip.

## 4. Layout and metrics (390 pt wide reference)

- Side margin 24 for text, 16 for wells and the CTA.
- Header row 44 high: workout name + elapsed time (sub, 14) left; "Finish" raised capsule right (height 34, padding 16).
- Exercise tabs: plain text, 22 gap, 44 high tap area. Active = ink 600 with a 6 pt accent dot (glowing) before it; others = sub 500. "+" icon at the end.
- Title 20 below tabs. Set chips 18 below title: height 36, capsule, gap 8. Done chip = raised, small check (sub) + "95 × 8". Current chip = transparent with accent ring, label "Set 3".
- Hero numeral 44 below chips, centred, unit to its right on the baseline.
- Ruler well 18 below numeral: height 80, inset 16, radius 24. Ticks hang from 14 pt below the top edge, spacing 13 pt per 2.5 kg, minor 14 high, major (every 5 kg) 26 high, 1.5 wide, round caps. Labels every 10 kg at the bottom. Both ends fade into the well colour over the outer 30%. Needle: 2 pt wide, 40 high, accent with glow, fixed at centre, with a 12×7 accent triangle notch at the top edge. Last-time marker: 5 pt hollow ring (sub, 1.5 stroke) under the tick of last session's weight; the same ring glyph precedes the "Last time 92.5 × 8" line at the bottom.
- "REPS" caps label 26 below the ruler; reps well 10 below it: height 64, inset 16, capsule. Numbers 36 wide each; opacity by distance from selected: 80%, 55%, 32%, 14%. Selected sits in a 52 pt knob.
- Bottom block pinned: info row 44 high (last time left; "Note", "RPE" text buttons right, sub 14), 12 gap, CTA height 62, capsule, 26 from bottom.
- Rest state: same header/tabs/title/chips (current chip becomes a small well, sub text). "REST" caps label in accent, countdown 128 left-aligned at margin 24 with "of 1:30" on the baseline at the right. Below: a well (radius 24, padding 18×16) containing 44 vertical ticks; remaining time = 28 pt tall accent ticks (dark: soft glow), elapsed = 12 pt tall tick-colour ticks. Then three raised capsules (height 48, gap 8): "−15 s", "Pause", "+15 s". Bottom: "Up next Set 3 · 95 × 8" + "Edit set 2", then secondary (raised) CTA "Skip rest".
- Minimum tap target 44.

## 5. Behaviour the style implies

- Ruler: drag horizontally, snaps to the plate step from Settings (2.5 kg default), light haptic per tick, inertial. Tapping the hero numeral still opens the number pad.
- Reps: drag or tap a number; the row slides so the selected value is always under the knob.
- Lit rest ticks go out one by one from the right.

## 6. Applying to the other screens

- Lists (history, exercises, settings rows): raised cards, radius 24, 16 inset; rows 56 high separated by 1 px ink-at-8% lines, no chevron clutter.
- Read-only data strips (calendar month, charts): place inside a well. Chart lines in ink, the selected point/bar in accent with glow, grid as tick-colour ticks rather than lines.
- Segmented controls: a well with a knob-style selected segment (same as the reps picker).
- One primary CTA per screen, pinned bottom, same 62 pt capsule.
- Tab bar: plain icons + labels, active in ink, inactive in sub, accent dot under the active one. No tinted backgrounds.

## 7. Other screens (mockups added 2026-12-06)

Canvas row "Dial: other screens" (DialStart, DialHistory, DialProgress, DialSettings, plus Light versions). Rendered preview: `dial-screens-preview.png`. Mockup source: `design/mockups/gen2.py` (it reuses `design/mockups/gen.py`).

- **Start**: date line (sub 14) + round raised settings button (44). Title "Workout". Week strip in a well: seven bars 6 pt wide, trained day = 34 pt ink bar, rest day = 12 pt tick-colour bar, today = accent bar with glow; day letters below. Summary line under the well. "TEMPLATES" caps label with a "New" text button; templates in one raised card, rows 72 high (name Display 18/600, exercise list sub 13, last-done sub 13, chevron). Primary CTA "Start empty workout" pinned above the tab bar.
- **History**: title + month name with prev/next chevrons. Month grid in a well; weekday letters caps 11. Trained days are 36 pt knobs; today's knob gets the 1.5 pt accent ring; plain days are sub text, future days at 45%. Workout list in one raised card, rows 68 high; PR count shown as accent dot + "1 PR" in ink.
- **Progress**: title + raised exercise picker capsule. Metric switch = well with a knob segment (40 high). Hero value Display 88 with the numeral gradient, unit, and "+18 kg since October" on the right. Chart in a well: 2 pt ink line, faint area fill, latest point = 5 pt accent dot with a dashed accent drop line, x-axis drawn as ticks (no grid lines). Recent sessions in a raised card, rows 52.
- **Settings**: title + raised "Done". Groups with caps labels; each group one raised card, rows 60 high. Two- or three-way choices use a small well with a knob segment (32 high); other values are sub text + chevron.
- **Tab bar**: hairline on top (ink 7-8%), three items (Workout, History, Progress), 22 pt stroke icons at 1.8 weight, label 11; active = ink 600 with a 4 pt accent dot below, inactive = sub.
