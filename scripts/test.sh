#!/bin/sh
set -eu
root=$(CDPATH='' cd -- "$(dirname -- "$0")/.." && pwd)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
xcrun swiftc -parse-as-library "$root/Pearcleaner/Logic/CleanupSafety.swift" \
    "$root/scripts/test-cleanup-safety.swift" -o "$work/cleanup-tests"
"$work/cleanup-tests"
