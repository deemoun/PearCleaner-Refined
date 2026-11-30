# Working on PearCleaner Refined

PearCleaner Refined targets macOS 27 on Apple Silicon. The Finder bundle is `PearCleaner Refined.app`, its bundle ID is `com.deemoun.PearCleanerRefined`, and the CLI command is `refined`.

## Build and test

Run the cleanup regression suite with `./scripts/test.sh`. After changing app code, use Xcode 27 to build the same configuration shipped to users:

```sh
./scripts/build-release.sh
"./build/Build/Products/Release/PearCleaner Refined.app/Contents/MacOS/Refined" --help
```

| Build | Entry point | Privileged helper |
| --- | --- | --- |
| Public release | `./scripts/build-release.sh` with default settings | Ad-hoc signed. Omits the helper executable and launch daemon plist. Supported operations can request administrator authorization on demand. |
| Developer ID build | `./scripts/build-with-helper.sh` | Includes `PearCleanerRefinedHelper`. The script prompts for the Team ID and requires a matching Developer ID Application certificate and private key in Keychain. |

The helper source directory and Xcode target are named `PearcleanerHelper`. Its **executable** is `Contents/MacOS/PearCleanerRefinedHelper`. Its launch daemon and Mach service use `com.deemoun.PearCleanerRefined.Helper`. Keep the signing checks intact. `RefinedSentinel` is the separate Trash watcher and ships in the public build.

## Cleanup and privacy

- Use the same ownership checks and directory exclusions in the GUI and CLI. Stop orphan scans when the installed-app inventory is incomplete. Preserve existing exclusions when changing the app identity.
- Confirm **Move to Trash** and revalidate the selection before moving files. Use disposable fixtures for Trash, restore, and cancellation tests.
- Keep update checks manual by default. In manual mode, opening or scrolling through Updates makes zero requests. Load external release notes only on click.

## Release workflow

For a version bump, update the Xcode version and build number, `Builds/changes.md`, `announcements.json`, and the README release-notes link. Verify the version in the built app’s Info.plist.

**Build PearCleaner Refined** runs on manual dispatch by `deemoun` from `main`. The tag must match the app version. CI extracts the ZIP, checks that the helper and its registration plist are absent, verifies the bundle signature, and runs the extracted executable. It attaches one asset, `PearCleaner-Refined-macOS27-arm64-unsigned.zip`, to a draft release.

Preserve unrelated local changes. Ask before committing and separately before pushing. Publish a draft only with explicit approval.
