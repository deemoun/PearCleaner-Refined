#!/bin/sh
set -eu

root=$(CDPATH='' cd -- "$(dirname -- "$0")/.." && pwd)
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
products="$root/build/Build/Products/Release"
app="$products/PearCleaner Refined.app"
binary="$app/Contents/MacOS/Refined"

xcodebuild -project "$root/Pearcleaner.xcodeproj" \
    -scheme 'Pearcleaner Release' -configuration Release \
    -destination 'generic/platform=macOS' \
    -derivedDataPath "$root/build" -onlyUsePackageVersionsFromResolvedFile \
    CODE_SIGNING_ALLOWED=YES CODE_SIGN_STYLE=Manual CODE_SIGN_IDENTITY="-" ENABLE_HARDENED_RUNTIME=NO DEVELOPMENT_TEAM="" clean build

test -x "$binary"
codesign --verify --deep --strict "$app"
printf 'App: %s\nBinary: %s\n' "$app" "$binary"
