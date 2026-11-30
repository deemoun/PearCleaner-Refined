# Working on PearCleaner Refined

This repository contains the Swift and SwiftUI app for Apple Silicon Macs running macOS 27. The display name is PearCleaner Refined. The built bundle is `PearCleaner Refined.app`, the bundle identifier is `com.deemoun.PearCleanerRefined`, and the CLI command is `refined`.

## Cleanup and privacy

- Keep GUI and CLI ownership rules consistent. Honor exclusions and skip ambiguous targets or incomplete inventories.
- Keep the Move to Trash confirmation and revalidate the selected paths before moving them. Test file operations with disposable fixtures.
- Update checks default to manual. Opening Updates or scrolling should make zero requests. Fetch external release notes only on an explicit click.

## Local verification

Run `./scripts/test.sh` for the non-destructive cleanup tests. After changing the app, run `./scripts/build-release.sh` with Xcode 27 and inspect the unsigned bundle at `build/Build/Products/Release/PearCleaner Refined.app`. For version changes, check the built Info.plist and update the release notes used by the draft workflow.

## Git and releases

Preserve unrelated local changes. Ask before committing and ask separately before pushing. Release CI is owner-dispatched from main and creates a draft with one unsigned Apple Silicon ZIP. Publishing requires explicit approval.
