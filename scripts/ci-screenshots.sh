#!/bin/bash
# Installs the built app in an iPhone simulator and screenshots the main screens,
# using the app's DEBUG launch arguments (demo data, never real data).
# Usage: scripts/ci-screenshots.sh <products-dir> <output-dir>
set -euo pipefail

products="$1"
out="$2"
mkdir -p "$out"

app="$(find "$products" -maxdepth 1 -name '*.app' | head -1)"
[ -n "$app" ] || { echo "No .app found in $products"; exit 1; }
bundle_id="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$app/Info.plist")"

# Newest available iPhone simulator, preferring a plain or Pro model.
udid="$(xcrun simctl list devices available -j | python3 -c '
import json, sys, re
d = json.load(sys.stdin)["devices"]
best = None
for runtime, devs in d.items():
    m = re.search(r"iOS-(\d+)-(\d+)", runtime)
    if not m:
        continue
    ver = (int(m.group(1)), int(m.group(2)))
    for x in devs:
        n = x["name"]
        if not n.startswith("iPhone"):
            continue
        rank = (ver, 0 if re.fullmatch(r"iPhone \d+( Pro)?", n) else -1, n)
        if best is None or rank > best[0]:
            best = (rank, x["udid"], n, runtime)
if best is None:
    sys.exit("no iPhone simulator available")
print(best[1])
sys.stderr.write("Using %s on %s\n" % (best[2], best[3]))
')"

xcrun simctl boot "$udid" || true
xcrun simctl bootstatus "$udid" -b
xcrun simctl status_bar "$udid" override --time "9:41" --batteryState charged --batteryLevel 100 || true
xcrun simctl install "$udid" "$app"

shot() {
  local name="$1"; shift
  xcrun simctl terminate "$udid" "$bundle_id" >/dev/null 2>&1 || true
  xcrun simctl launch "$udid" "$bundle_id" -demoData "$@" >/dev/null
  sleep 6
  xcrun simctl io "$udid" screenshot "$out/$name.png" >/dev/null
  echo "saved $name.png"
}

for mode in light dark; do
  shot "start-$mode"     -tab workout  -appearance "$mode"
  shot "live-$mode"      -tab workout  -appearance "$mode" -demoLogged
  shot "rest-$mode"      -tab workout  -appearance "$mode" -demoRest
  shot "history-$mode"   -tab history  -appearance "$mode"
  shot "progress-$mode"  -tab progress -appearance "$mode"
done
shot "number-pad"      -tab workout  -appearance light -demoPad
shot "add-exercise"    -tab workout  -appearance light -demoLogged -exercises
shot "workout-detail"  -tab history  -appearance light -detail
shot "settings"        -tab workout  -appearance light -settings
shot "live-dumbbell-dark"  -tab workout -appearance dark  -demoLogged -demoExercise "Incline dumbbell press"
shot "live-dumbbell-light" -tab workout -appearance light -demoLogged -demoExercise "Incline dumbbell press"
shot "live-machine-dark"   -tab workout -appearance dark  -demoLogged -demoExercise "Leg press"
shot "live-cable-light"    -tab workout -appearance light -demoLogged -demoExercise "Lat pulldown"
shot "live-cable-dark"     -tab workout -appearance dark  -demoLogged -demoExercise "Lat pulldown"

xcrun simctl shutdown "$udid" || true
ls -la "$out"
