<p>
  <img src="Pearcleaner/Resources/Glass.icon/Assets/cyber-pear.png" alt="PearCleaner Refined cyber pear logo" width="128">
  <a href="https://github.com/deemoun/PearCleaner-Refined/releases/latest"><img src="https://img.shields.io/badge/Download_for_Apple_Silicon-237A47?style=for-the-badge" alt="Download PearCleaner Refined for Apple Silicon"></a>
</p>

# PearCleaner Refined

[![Open pull requests](https://img.shields.io/github/issues-pr/deemoun/PearCleaner-Refined)](https://github.com/deemoun/PearCleaner-Refined/pulls)
[![Open issues](https://img.shields.io/github/issues/deemoun/PearCleaner-Refined)](https://github.com/deemoun/PearCleaner-Refined/issues)
[![Commits on main](https://img.shields.io/github/commit-activity/t/deemoun/PearCleaner-Refined/main?label=commits%20on%20main)](https://github.com/deemoun/PearCleaner-Refined/commits/main)

PearCleaner Refined is an independent fork of [Pearcleaner by alienator88](https://github.com/alienator88/Pearcleaner). This fork modernizes Pearcleaner for Apple Silicon Macs running macOS 27 Golden Gate. It brings app cleanup, installer receipt management, and App Store and Sparkle update checks to a single supported platform.

PearCleaner Refined uses the bundle ID `com.deemoun.PearCleanerRefined`, the URL scheme `refined://`, and the optional CLI command `refined`. It keeps its own preferences, helper, Sentinel agent, and undo history.

[Release notes for 6.0.4](Builds/changes.md)

## Screenshots

<img src="docs/screenshots/magnet-cleanup-review.png" alt="Magnet and its four related items selected for Move to Trash" width="400">
<img src="docs/screenshots/installed-apps-list.png" alt="Installed apps in list view beside the Macintosh HD storage summary" width="400">
<img src="docs/screenshots/installed-apps-grid.png" alt="Installed apps in grid view with their icons and sizes" width="400">

## Build from source

Install Xcode 27 with the macOS 27 SDK and open it once to finish setup. The script uses `/Applications/Xcode.app` by default. Set `DEVELOPER_DIR` to use another Xcode installation. The first build needs internet access to fetch the project's pinned Swift packages.

```sh
git clone https://github.com/deemoun/PearCleaner-Refined.git
cd PearCleaner-Refined
./scripts/build-release.sh
```

The unsigned app is at `build/Build/Products/Release/PearCleaner Refined.app`. To check that the executable starts:

```sh
"./build/Build/Products/Release/PearCleaner Refined.app/Contents/MacOS/Refined" --help
```

Run `./scripts/test.sh` for the non-destructive cleanup tests. Fixtures live in a temporary directory.

### Draft releases

To create a draft, sign in as `deemoun`, open **Actions → Build PearCleaner Refined → Run workflow**, select **main**, and enter an unused release tag. The workflow runs only on manual dispatch. Both the original run and any rerun require the `deemoun` account to execute the release job. It tests, builds with an ad-hoc signature for bundle integrity, verifies the extracted ZIP, and attaches `PearCleaner-Refined-macOS27-arm64-unsigned.zip` to a draft for review. Publishing is manual.

GitHub provides the Apple Silicon build machine through its `xcode-27` runner. The workflow verifies macOS 27 and the macOS 27 SDK before building.

The release build and command-line startup have been verified on macOS 27.2.1 with Xcode 27.2. The privileged helper and end-to-end package removal still need runtime testing.

## Privileged helper

The optional privileged helper (`com.deemoun.PearCleanerRefined.Helper`) is a local macOS service that runs commands as root for Refined. It handles tasks such as moving protected files and managing system services. Enable or disable it in Helper settings. macOS manages approval, and the helper verifies the calling app’s signing identity. The unsigned local build supports browsing and update checks; testing helper operations requires a signed build.

The public ad-hoc ZIP omits the privileged helper executable and its launch daemon registration. Moving protected files to the Trash or restoring them can request administrator authorization for the batch. System service management and installing the CLI link in a protected directory can also request authorization. macOS handles the password prompt. Thinning protected app bundles still requires the signed helper. To build with the permanent helper, install your **Developer ID Application** certificate and private key in Keychain, then run `./scripts/build-with-helper.sh`. Enter your 10-character Apple Developer Team ID when prompted. The script selects a valid local signing identity for that team and asks you to choose if several match. It does not request your Apple Account password. Test helper registration and authorization on a separate Mac before distribution. This script does not notarize the app.

## Privacy

PearCleaner Refined has no telemetry or automatic crash reporting. App scans and cleanup run locally. Update checks are manual by default. When you check for updates, each host you contact can see your IP address and the time of the request.

- **GitHub** receives requests for Refined’s releases and announcements in the `deemoun/PearCleaner-Refined` repository. Use **Refresh** or **Announcement** to check manually. Selecting **Daily**, **Weekly**, or **Monthly** enables automatic requests, including release notes and announcements on launches between scheduled checks. Choose **Never** to keep these checks manual.
- **Apple** receives the bundle ID or App Store ID of each App Store app you check, along with the storefront country. **Check Selected** limits the lookup to your selection. **Check All** looks up all eligible apps for the enabled sources.
- **App publishers** receive requests for their apps’ Sparkle update feeds, which can reveal which app you checked. Some publishers host their feeds on GitHub. Inline release notes come with the update result. Clicking **Load release notes** contacts the displayed host for external notes.

Opening Updates, scrolling, and selecting a result use local data in manual mode. **General → Load app updates on startup** separately controls automatic checks for installed apps and is off by default.

## Confirming cleanup

Review the selected files before moving them to the Trash. Package uninstallation also removes the installation receipt after the selected files have been moved. **Forget Receipt** removes only the installation record. Removing a Python package or stripping an app architecture modifies the installation directly.

The command-line operations `uninstall`, `uninstall-all`, and `remove-orphaned` display their targets and require typing `YES` in an interactive terminal. Changing the privileged helper state also requires confirmation. Use `list` and `list-orphaned` to inspect candidates.

## Features
### Core
- **App Uninstall • Orphaned File Search • Development Environment Manager • File Search • App Lipo • PKG Manager • Plugin Manager • Services Manager • Apps Updater**
- Drag/drop apps, CLI support, and deep link automation
- List or Grid view with badges for web/iOS apps
- Pearcleaner self-uninstall and other options

### Utilities
- Prune unused app translations, keeping only preferred languages
- Strip unneeded architectures from universal apps without requirement of lipo binary from xcode tools
- **Sentinel Monitor**: Automatic cleanup when apps hit Trash (~2MB RAM)
- Export app bundles and file lists
- Basic Steam games support

### Customization
- Theme system with custom colors
- Include/exclude directories for searching
- Adjustable search sensitivity

## Issues
For a problem specific to this fork, include your macOS version, Xcode version, and steps to reproduce it in a [pull request](https://github.com/deemoun/PearCleaner-Refined/pulls).

## Requirements
> [!NOTE]
> - Full Disk permission to search for files
> - Privileged Helper to perform actions on system folders

This fork supports Apple Silicon Macs running macOS 27.x Golden Gate.

## License and credits

PearCleaner Refined is based on Pearcleaner by Alin Lupascu (alienator88). The fork retains the upstream Apache 2.0 license with the Commons Clause condition. The app includes the full license in its Resources folder. [License and attribution](LICENSE.md)
