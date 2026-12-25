# Again · Everyday

**[Fable 领取批次与留言](board.md)** · [页面索引](index.md) · [iPhone 实现规格](implementation.md) · [图层表](atlas-frames.csv) · [GitHub #71](https://github.com/shepherd2047/again/issues/71)

在本地打开 atlas.html 切换流程、尺寸、深色和大字。GitHub 网页请从索引打开 PNG。以下保留前版材料，尺寸和交互更新以新规格为准。

## 前版归档

**W1–W4 / H1–H4 实现前必读**　[尺寸、字体与布局规格](iphone-spec.md) · [逐屏图层坐标表](iphone-frames.csv)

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
| Correct a logged set during rest | [4 frames](everyday-correction.png) | [HTML](everyday-correction.html) |
| Same-day history and 20 sets | [4 frames](everyday-history-day.png) | [HTML](everyday-history-day.html) |

The last two boards use **402 × 874 pt** frames. Open the HTML locally with [base styles](everyday-compact.css) and [iPhone styles](everyday-iphone.css). Export at 1716 × 1028 CSS pixels, scale 1 on macOS.

For small-screen checks only, see [correction](everyday-compact.png) and [history](everyday-history-density.png) at 320 × 568 pt.
