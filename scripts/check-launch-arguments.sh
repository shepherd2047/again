#!/bin/bash
# Run before installing on a phone. With no paths, check all shared Tally schemes.
set -eu
if (( $# == 0 )); then
    cd "$(dirname "$0")/.."
    set -- Tally.xcodeproj/xcshareddata/xcschemes/*.xcscheme
fi

# Xcode can put several arguments in one entry. Match whole flags, including
# quoted flags, and treat missing enablement as unsafe unless explicitly disabled.
entries='/Scheme/LaunchAction/CommandLineArguments/CommandLineArgument[not(@isEnabled="NO" or @isEnabled="false" or @isEnabled="0")]'
tokens="concat(' ', normalize-space(translate(translate(@argument, '\"', ''), \"'\", '')), ' ')"
status=0
for scheme in "$@"; do
    for flag in -noSeed -demoData -atlas; do
        query="boolean($entries[contains($tokens, ' $flag ')])"
        found=$(/usr/bin/xmllint --nonet --xpath "$query" "$scheme") || exit 2
        if [[ $found == true ]]; then
            echo "$scheme: LaunchAction enables $flag, which can overwrite workout history" >&2
            status=1
        fi
    done
done
exit "$status"
