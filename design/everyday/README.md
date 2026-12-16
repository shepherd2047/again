# Again · Everyday

[Fable implementation handoff](fable.md) · [Editable Figma board](https://www.figma.com/design/1EWU0AHYDS5qVJdP6Hjni3?node-id=1-2) · [Shared components](https://www.figma.com/design/1EWU0AHYDS5qVJdP6Hjni3?node-id=2-2)

![Six screens exported from Figma](everyday-preview.png)

The top row follows Train → Workout → Summary. The second row shows History → Workout detail → Progress. Each frame measures 390 × 844. The progress chart uses a three-month filter to cover the full six-session sample. The calendar follows December 2026.

Edit text, chart marks and calendar dates directly in Figma. The component shelf contains the set states, status bar, exercise icon and tab bars. The character artwork and wordmark are replaceable raster layers. Figma holds the six core screens. The additional boards below have local HTML sources.

Original concept sheets: [training](art-4.png) and [history](history-progress.png).

## Interaction boards

| Task | Static frames | Source |
| --- | --- | --- |
| Filter, create and return with selection | [4 frames](everyday-exercise-picker.png) | [HTML](everyday-exercise-picker.html) |
| Reps, assistance, distance and time | [3 frames](everyday-recording-types.png) | [HTML](everyday-recording-types.html) |
| Reorder, undo and export | [5 frames](everyday-management.png) | [HTML](everyday-management.html) |
| Correct a logged set during rest | [4 frames](everyday-compact.png) | [HTML](everyday-compact.html) |
| Same-day history and 20 sets | [4 frames](everyday-history-density.png) | [HTML](everyday-history-density.html) |

The last two boards share [compact styles](everyday-compact.css). Open the HTML locally. Export each board at 1388 × 720 CSS pixels, scale 1, with system fonts on macOS.
