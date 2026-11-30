#!/bin/sh
set -eu

root=$(CDPATH='' cd -- "$(dirname -- "$0")/.." && pwd)
printf 'Enter your 10-character Apple Developer Team ID: ' >&2
IFS= read -r team_id || { echo 'No Team ID entered.' >&2; exit 1; }
case "$team_id" in
    *[!A-Z0-9]*|'') echo 'Expected an uppercase alphanumeric Team ID.' >&2; exit 1 ;;
esac
[ "${#team_id}" -eq 10 ] || { echo 'The Team ID must contain 10 characters.' >&2; exit 1; }

identities=$(/usr/bin/security find-identity -v -p codesigning)
matches=$(printf '%s\n' "$identities" | awk -F'"' -v suffix=" ($team_id)" '
    $2 ~ /^Developer ID Application: / && substr($2, length($2)-length(suffix)+1) == suffix { print $1 $2 }
')
case "$matches" in
    '') echo "No valid Developer ID Application identity for $team_id. Install the certificate and its private key in Keychain." >&2; exit 1 ;;
    *'
'*) echo 'Multiple signing identities match. Select one by its certificate hash:' >&2
        printf '%s\n' "$matches" >&2
        IFS= read -r hash || exit 1
        identity=$(printf '%s\n' "$matches" | awk -v hash="$hash" '$2 == hash { print $2 }')
        [ -n "$identity" ] || { echo 'Unknown certificate hash.' >&2; exit 1; } ;;
    *) identity=$(printf '%s\n' "$matches" | awk '{ print $2 }') ;;
esac
export DEVELOPER_TEAM_ID="$team_id" DEVELOPER_ID_APPLICATION="$identity"
exec "$root/scripts/build-release.sh"
