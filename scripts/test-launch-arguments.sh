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
echo "Shared scheme and launch argument fixtures passed."
