# Showcase page: handoff

A scroll-driven animated page that shows the app to friends. It was built on the
Windows PC and stopped half way through a second round, so read "State" before
trusting anything.

## What is here

- `build.py`: the generator. `python build.py` downloads the screenshots artifact
  of the latest successful `build.yml` run on `main` (via `gh`), converts them to
  webp and writes `site/index.html` + `site/img/` + `site/fonts/`.
  `--if-changed` exits 3 when main has not moved (uses `state.json`);
  `--local DIR` builds from a folder of PNGs instead of downloading.
  Debug: open the page with `#solo=<scene id>:<progress 0..1>` to freeze a scene.
- `site/`: the last local build (may not match what is published).
- `parts/img/`: three cropped screenshots prepared for the playable demo.
- `wordmark-options.png`: four variants of the "Again" wordmark to choose from.

## Published copy

claude.ai artifact "Again", https://claude.ai/artifact/GCayg6J7hck5yGhYe7TmdW
(private to the owner until shared). The published version is the FIRST animated
round: hero, fast logging, ruler, barbell / dumbbell / weight stack scenes,
history and progress. Nothing from the second round is published. The hourly
sync task on the PC is paused.

## State of the second round (unfinished, unreviewed)

`build.py` was being edited when work stopped. It parses, but nobody has looked
at its output since. In progress in it:

- six more equipment scenes (kettlebell, dip belt, assisted, reps, timed, distance)
- looser tracking on the "Again" wordmark and word headings: at -.055em the
  letters collided and the owner found it clumsy; they have not picked a variant
  from `wordmark-options.png` yet
- a story beat for the exercise rail (PR #7)

Asked for but not started, or barely:

- a playable web version of the live workout screen as the page's finale: drag
  the weight ruler (plates update live), reps dial, log a set, rest timer,
  switch exercises, four bottom tabs with the workout bar from PR #14. Planned as
  `parts/90-demo.html`.
- story beats for PR #13 (dashboard tab) and PR #14 (browse tabs during a
  workout). Planned as `parts/50-dashboard.html`, `parts/60-background-tabs.html`.
- the `parts/NN-*.html` include mechanism in `build.py` (each part one
  `<section>`, scoped CSS, JS in an IIFE). Check whether it exists before relying
  on it.

## Owner's taste, learned the hard way

- Almost no text; say it with animation.
- Light/dark comparison, "how it was built" and "what is next" are of no interest.
- The sample workout should show off the equipment drawings.
- Demo data only. The repo is public.
