#!/bin/sh
set -eu

root=$(CDPATH='' cd -- "$(dirname -- "$0")/.." && pwd)
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
products="$root/build/Build/Products/Release"
app="$products/PearCleaner Refined.app"
binary="$app/Contents/MacOS/Refined"

# CI defaults to a certificate-free build. A maintainer can select a local Developer ID identity.
if [ -n "${DEVELOPER_ID_APPLICATION:-}" ]; then
    : "${DEVELOPER_TEAM_ID:?Set DEVELOPER_TEAM_ID for a Developer ID release}"
    case "$DEVELOPER_ID_APPLICATION" in
        "Developer ID Application: "*) ;;
        *[!A-Fa-f0-9]*|'') echo "Expected a Developer ID Application identity or certificate hash" >&2; exit 1 ;;
        *) [ "${#DEVELOPER_ID_APPLICATION}" -eq 40 ] || { echo "Invalid certificate hash" >&2; exit 1; } ;;
    esac
    set -- "CODE_SIGN_IDENTITY=$DEVELOPER_ID_APPLICATION" "DEVELOPMENT_TEAM=$DEVELOPER_TEAM_ID" ENABLE_HARDENED_RUNTIME=YES
else
    set -- CODE_SIGN_IDENTITY=- DEVELOPMENT_TEAM= ENABLE_HARDENED_RUNTIME=NO
fi

xcodebuild -project "$root/Pearcleaner.xcodeproj" \
    -scheme 'Pearcleaner Release' -configuration Release \
    -destination 'generic/platform=macOS' \
    -derivedDataPath "$root/build" -onlyUsePackageVersionsFromResolvedFile \
    CODE_SIGNING_ALLOWED=YES CODE_SIGN_STYLE=Manual "$@" clean build

test -x "$binary"
if [ -z "${DEVELOPER_ID_APPLICATION:-}" ]; then
    # Remove the optional daemon from the generated public bundle, then seal its final contents.
    rm "$app/Contents/MacOS/PearCleanerRefinedHelper" "$app/Contents/Library/LaunchDaemons/com.deemoun.PearCleanerRefined.Helper.plist"
    codesign --force --sign - --preserve-metadata=identifier,entitlements "$app"
fi
codesign --verify --deep --strict "$app"
if [ -n "${DEVELOPER_ID_APPLICATION:-}" ]; then
    for item in "$app" "$app/Contents/MacOS/PearCleanerRefinedHelper"; do
        codesign --verify --strict -R="anchor apple generic and certificate leaf[subject.OU] = \"$DEVELOPER_TEAM_ID\" and certificate leaf[field.1.2.840.113635.100.6.1.13] exists" "$item"
    done
fi
printf 'App: %s\nBinary: %s\n' "$app" "$binary"
