#!/bin/bash
set -eu
check="$(dirname "$0")/check-launch-arguments.sh"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
scheme="$tmp/Run Tests.xcscheme"

expect() {
    local expected=$1 actual=0
    shift
    "$check" "$@" >"$tmp/log" 2>&1 || actual=$?
    if [[ $actual != "$expected" ]]; then
        cat "$tmp/log" >&2
        echo "Expected exit $expected, got $actual for $*" >&2
        exit 1
    fi
}

fixture() {
    cat > "$scheme" <<XML
<Scheme>
  <TestAction><CommandLineArguments><CommandLineArgument argument="-noSeed" isEnabled="YES"/></CommandLineArguments></TestAction>
  <LaunchAction><CommandLineArguments>
    <CommandLineArgument argument="-demoData" isEnabled="NO"/>
    <CommandLineArgument isEnabled="YES" argument="$1"/>
  </CommandLineArguments></LaunchAction>
</Scheme>
XML
}

expect 0
fixture '-atlasPreview -noSeedExtra -tab history'
expect 0 "$scheme"
cp "$scheme" "$tmp/safe.xcscheme"
for args in '-noSeed' '-tab history -demoData' '-atlas training' '&quot;-noSeed&quot;' '-tab history&#9;-atlas training'; do
    fixture "$args"
    expect 1 "$tmp/safe.xcscheme" "$scheme"
done
fixture '-atlas training -noSeed'
expect 1 "$scheme"
grep -q 'enables -atlas' "$tmp/log"
grep -q 'enables -noSeed' "$tmp/log"
echo '<Scheme>' > "$scheme"
expect 2 "$scheme"
# Exercise default discovery independently of the checkout's project name.
for name in Tally Again; do
    root="$tmp/$name"
    mkdir -p "$root/scripts"
    cp "$(dirname "$0")/check-launch-arguments.sh" "$root/scripts/"
    check="$root/scripts/check-launch-arguments.sh"
    dir="$root/$name.xcodeproj/xcshareddata/xcschemes"
    mkdir -p "$dir"
    expect 2
    grep -q 'No shared Xcode schemes' "$tmp/log"
    cp "$tmp/safe.xcscheme" "$dir/$name.xcscheme"
    expect 0
    scheme="$dir/Extra Demo.xcscheme"
    fixture '-demoData'
    expect 1
    grep -q 'Extra Demo.xcscheme: LaunchAction enables -demoData, a demo launch argument' "$tmp/log"
done
echo "Shared scheme and launch argument fixtures passed."
