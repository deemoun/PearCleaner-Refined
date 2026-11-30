# PearCleaner Refined 6.0.4

- Adopted the full app identity and renamed the helper to PearCleanerRefinedHelper. Existing scan folders and exclusions carry over. Review macOS permissions after upgrading.
- The public ZIP ships without the privileged helper. Protected Trash operations can request administrator authorization when needed. External links ask before changing scan folders or exclusions.
- Fixed command output handling and GUI startup from launchers that inherit a terminal environment.

## Fixed in 6.0.3

- Fixed the invalid bundle signature that caused macOS to report the 6.0.2 download as damaged. The app now has an ad-hoc signature and is distributed without Apple notarization.
- The download is named `PearCleaner-Refined-macOS27-arm64-unsigned.zip` and contains **PearCleaner Refined.app**. Before creating a draft release, the build workflow runs the cleanup tests, extracts the ZIP, verifies the app and its embedded code, and runs the extracted executable.

## Included since the fork began

PearCleaner Refined is an independent fork of Pearcleaner for Apple Silicon Macs running macOS 27. It has its own app identity, preferences, update feed, and retro cybertech pear icon.

### Safer cleanup

- The app and command-line tool use the same app folders and exclusions for orphan scans. Scans stop if the installed-app list is empty or a configured folder cannot be read.
- Cleanup protects shared browser profiles, local model stores, printer settings, Apple Shortcuts data, and the system Quick Look container. These protections also cover parent folders that contain protected items.
- Uninstall scans recognize containers belonging to an app’s embedded extensions and check for other installed owners, including duplicate installations. Scans can also find the app’s recent-document list. Removing that list leaves the documents themselves in place.
- **Move to Trash** shows the size of the selection. Its confirmation uses a Trash icon and defaults to **Cancel**. Refined rechecks ownership before moving files. Cancelling confirmation or authorization preserves the files and their lock flags.

### Updates and appearance

- Update checks are manual by default. Opening Updates and scrolling through results make no network requests in manual mode. Use **Check Selected** or **Check All** to start a check, and **Load release notes** to fetch external notes.
- Choose regular glass, clear glass, or solid panels. Enabling **Reduce Transparency** in macOS automatically selects solid panels.
- Helper and Full Disk Access reminders appear at the top of the window and can be dismissed separately. The Support button in About opens this fork’s GitHub issue tracker.

### macOS integration and reliability

- Fixed a startup crash by reading the cache and temporary directory paths directly from macOS. Updated how Trash, undo, and background service operations run system commands and handle failures.
- Removed the Finder extension. The **Uninstall with PearCleaner Refined** Finder service remains available.
- Removed Homebrew integration and the unused password cache, including its Keychain code and settings. Refined runs on Apple Silicon and still recognizes Intel-only, Apple Silicon, and universal apps during scans.
