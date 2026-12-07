#!/bin/bash
# Screenshots of the main screens from an iPhone simulator, using the app's
# DEBUG launch arguments (demo data, never real data).
#
#   scripts/ci-screenshots.sh names
#       List every screenshot name.
#   scripts/ci-screenshots.sh boot [name...]
#       Check the names, then start booting the simulator and return at once,
#       so the boot overlaps the compile.
#   scripts/ci-screenshots.sh shoot <products-dir> <output-dir> [name...]
#       Wait for the simulator, install the app and save <name>.png for each name.
#
# No names, or "all", means the full set. Any screen also takes a -light or
# -dark suffix (number-pad-dark, settings-dark, ...).
#
# Environment (all optional):
#   SIM_OS      iOS version of the simulator, e.g. 26.2 (default, and the
#               fallback when that version is not installed: newest)
#   SIM_DEVICE  exact device name, e.g. "iPhone 17" (default: newest plain or Pro iPhone)
#   SIM_SET     directory of a private simulator device set (created if missing),
#               so a booted device can be cached between runs
#   SHOT_DEBUG  1 prints every readiness poll
set -euo pipefail

ALL_SHOTS="start-light live-light rest-light history-light progress-light
start-dark live-dark rest-dark history-dark progress-dark
number-pad add-exercise workout-detail settings"

state="${RUNNER_TEMP:-${TMPDIR:-/tmp}}/ci-sim"
mkdir -p "$state"

now() { perl -MTime::HiRes=time -e 'printf "%.1f", time'; }
since() { perl -e 'printf "%.1f", $ARGV[1] - $ARGV[0]' "$1" "$(now)"; }
sim() {
  if [ -n "${SIM_SET:-}" ]; then xcrun simctl --set "$SIM_SET" "$@"; else xcrun simctl "$@"; fi
}

# Launch arguments for one screenshot name; fails on an unknown name.
shot_args() {
  local name="$1" screen mode=light
  case "$name" in
    *-light) screen="${name%-light}" ;;
    *-dark)  screen="${name%-dark}"; mode=dark ;;
    *)       screen="$name" ;;
  esac
  case "$screen" in
    start)          echo "-tab workout -appearance $mode" ;;
    live)           echo "-tab workout -appearance $mode -demoLogged" ;;
    rest)           echo "-tab workout -appearance $mode -demoRest" ;;
    history)        echo "-tab history -appearance $mode" ;;
    progress)       echo "-tab progress -appearance $mode" ;;
    number-pad)     echo "-tab workout -appearance $mode -demoPad" ;;
    add-exercise)   echo "-tab workout -appearance $mode -demoLogged -exercises" ;;
    workout-detail) echo "-tab history -appearance $mode -detail" ;;
    settings)       echo "-tab workout -appearance $mode -settings" ;;
    *) return 1 ;;
  esac
}

# Expands "all"/nothing to the full set and rejects unknown names.
resolve_shots() {
  local list="$*" n bad=""
  if [ -z "${list// /}" ] || [ "$list" = "all" ]; then list="$ALL_SHOTS"; fi
  for n in $list; do
    shot_args "$n" >/dev/null || bad="$bad $n"
  done
  if [ -n "$bad" ]; then
    echo "::error::Unknown screenshot name(s):$bad. Valid names: $(echo $ALL_SHOTS) (any screen also takes -light or -dark)." >&2
    exit 1
  fi
  echo $list
}

# Prints "udid devicetype runtime name" of an existing iPhone simulator.
pick_device() {
  xcrun simctl list devices available -j | python3 -c '
import json, os, re, sys
want_os = os.environ.get("SIM_OS", "").strip()
want_dev = os.environ.get("SIM_DEVICE", "").strip()
found = []
for runtime, devs in json.load(sys.stdin)["devices"].items():
    m = re.search(r"iOS-(\d+)-(\d+)", runtime)
    if not m:
        continue
    ver = (int(m.group(1)), int(m.group(2)))
    for x in devs:
        n = x["name"]
        if want_dev:
            if n != want_dev:
                continue
        elif not n.startswith("iPhone"):
            continue
        rank = (ver, 0 if re.fullmatch(r"iPhone \d+( Pro)?", n) else -1, n)
        found.append((rank, x["udid"], x["deviceTypeIdentifier"], runtime, n))
if not found:
    sys.exit("no matching iPhone simulator (SIM_DEVICE=%r)" % want_dev)
wanted = [f for f in found if "%d.%d" % f[0][0] == want_os]
if want_os and not wanted:
    print("::warning::No iOS %s simulator on this runner; using the newest instead. Update SIM_OS in build.yml." % want_os, file=sys.stderr)
best = max(wanted or found)
print(best[1], best[2], best[3], best[4].replace(" ", "_"))
'
}

# Chooses the device (creating it in SIM_SET if needed) and records its UDID.
choose_device() {
  local udid type runtime name
  read -r udid type runtime name < <(pick_device)
  if [ -n "${SIM_SET:-}" ]; then
    mkdir -p "$SIM_SET"
    udid="$(sim list devices -j | python3 -c '
import json, sys
for devs in json.load(sys.stdin)["devices"].values():
    for x in devs:
        if x["name"] == "ci-phone" and x.get("isAvailable", True):
            print(x["udid"]); sys.exit()
')"
    if [ -n "$udid" ]; then
      echo "Reusing ci-phone from $SIM_SET"
    else
      udid="$(sim create ci-phone "$type" "$runtime")"
      echo "Created ci-phone in $SIM_SET"
    fi
  fi
  echo "Using ${name//_/ } on ${runtime##*.} ($udid)"
  echo "$udid" > "$state/udid"
}

start_boot() {
  local udid; udid="$(cat "$state/udid")"
  rm -f "$state/boot-finished" "$state/boot-failed"
  now > "$state/boot-started"
  (
    sim boot "$udid" || true
    if sim bootstatus "$udid" -b; then now > "$state/boot-finished"; else touch "$state/boot-failed"; fi
  ) </dev/null > "$state/boot.log" 2>&1 &
}

# One line per boot phase instead of the four lines a second bootstatus prints.
boot_summary() {
  [ -f "$state/boot.log" ] || return 0
  awk '
    /Elapsed=/ { e = $0; sub(/.*Elapsed=/, "", e); sub(/\.$/, "", e) }
    /Reason:/  { r = $0; sub(/.*Reason:/, "", r); sub(/ \(.*/, "", r)
                 if (r != last) { print "  " e " " r; last = r } }
    /Finished/ { print "  " e " Finished" }
  ' "$state/boot.log"
  if [ -f "$state/boot-started" ] && [ -f "$state/boot-finished" ]; then
    perl -e 'printf "Simulator boot took %.0fs\n", $ARGV[1] - $ARGV[0]' \
      "$(cat "$state/boot-started")" "$(cat "$state/boot-finished")"
  fi
}

# Saves a screenshot once the screen has stopped changing: two identical frames
# in a row that are not the blank launch screen. A screen that never stops
# (a running clock) is taken as it is after SETTLE_MAX seconds. A screen that
# is still blank then gets until BLANK_MAX, and fails the shot after that.
MIN_BYTES=300000
SETTLE_MAX=4
BLANK_MAX=90
settle() {
  local dest="$1" start same=0 frames=0 size
  start="$(now)"
  rm -f "$state/prev.png"
  while :; do
    sim io "$udid" screenshot "$state/cur.png" >/dev/null 2>&1
    frames=$((frames + 1))
    size="$(stat -f%z "$state/cur.png")"
    if [ "$size" -ge "$MIN_BYTES" ]; then
      if [ -f "$state/prev.png" ] && cmp -s "$state/cur.png" "$state/prev.png"; then
        settled="still after $(since "$start")s, $frames frames"; break
      fi
      if over "$start" "$SETTLE_MAX"; then
        settled="still moving after $(since "$start")s, kept frame $frames"; break
      fi
    elif over "$start" "$BLANK_MAX"; then
      settled="BLANK after $(since "$start")s"
      echo "::error::$(basename "$dest"): the app showed nothing within ${BLANK_MAX}s"
      failed=1; break
    fi
    [ "${SHOT_DEBUG:-0}" = 1 ] && echo "    poll +$(since "$start")s size=$size"
    mv "$state/cur.png" "$state/prev.png"
    sleep 0.2
  done
  mv "$state/cur.png" "$dest"
}
over() { perl -e 'exit(!($ARGV[1] - $ARGV[0] >= $ARGV[2]))' "$1" "$(now)" "$2"; }

shot() {
  local name="$1" t launched
  t="$(now)"
  # shellcheck disable=SC2046
  sim launch --terminate-running-process "$udid" "$bundle_id" -demoData $(shot_args "$name") >/dev/null
  launched="$(since "$t")"
  settle "$out/$name.png"
  echo "saved $name.png in $(since "$t")s (launch ${launched}s; $settled)"
}

mode="${1:-}"
[ $# -gt 0 ] && shift
case "$mode" in
  names)
    echo $ALL_SHOTS
    ;;

  boot)
    shots="$(resolve_shots ${1+"$@"})"
    echo "Screenshots: $shots"
    choose_device
    start_boot
    echo "Simulator is booting in the background."
    ;;

  shoot)
    products="$1"; out="$2"; shift 2
    shots="$(resolve_shots ${1+"$@"})"
    mkdir -p "$out"
    t0="$(now)"

    app="$(find "$products" -maxdepth 1 -name '*.app' | head -1)"
    [ -n "$app" ] || { echo "No .app found in $products"; exit 1; }
    bundle_id="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$app/Info.plist")"

    if [ ! -f "$state/udid" ]; then choose_device; start_boot; fi
    udid="$(cat "$state/udid")"

    t="$(now)"
    until [ -f "$state/boot-finished" ]; do
      if [ -f "$state/boot-failed" ] || over "$t" 900; then
        echo "::error::The simulator did not boot"; tail -20 "$state/boot.log"; exit 1
      fi
      sleep 1
    done
    echo "[time] waited $(since "$t")s more for the simulator"
    boot_summary
    if [ "${SHOT_DEBUG:-0}" = 1 ]; then
      uptime
      top -l 2 -n 12 -o cpu -stats pid,command,cpu,time | tail -14 || true
    fi

    t="$(now)"
    sim status_bar "$udid" override --time "9:41" --batteryState charged --batteryLevel 100 || true
    echo "[time] status_bar $(since "$t")s"
    t="$(now)"
    sim install "$udid" "$app"
    echo "[time] install $(since "$t")s"

    failed=0
    for name in $shots; do shot "$name"; done
    echo "[time] screenshots step total $(since "$t0")s"

    sim shutdown "$udid" || true
    ls -la "$out"
    exit "$failed"
    ;;

  *)
    sed -n '2,22p' "$0"
    exit 2
    ;;
esac
