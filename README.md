# PearCleaner-Refined

PearCleaner-Refined is an independent fork of [Pearcleaner by alienator88](https://github.com/alienator88/Pearcleaner). This fork modernizes Pearcleaner for Apple Silicon Macs running macOS 27 Golden Gate. It brings app cleanup, installer receipt management, and App Store and Sparkle update checks to a single supported platform.

## Build from source

Install Xcode 27 with the macOS 27 SDK and open it once to finish setup. The script uses `/Applications/Xcode.app` by default. Set `DEVELOPER_DIR` to use another Xcode installation. The first build needs internet access to fetch the project's pinned Swift packages.

```sh
git clone https://github.com/deemoun/PearCleaner-Refined.git
cd PearCleaner-Refined
./scripts/build-release.sh
```

The unsigned app is at `build/Build/Products/Release/Pearcleaner.app`. To check that the executable starts:

```sh
./build/Build/Products/Release/Pearcleaner.app/Contents/MacOS/Pearcleaner --help
```

The release build and command-line startup have been verified on macOS 27.2.1 with Xcode 27.2. The privileged helper and end-to-end package removal still need runtime testing.

## Confirming cleanup

Review the selected files before moving them to the Trash. Package uninstallation also removes the installation receipt after the selected files have been moved. **Forget Receipt** removes only the installation record. Removing a Python package or stripping an app architecture modifies the installation directly.

The command-line operations `uninstall`, `uninstall-all`, and `remove-orphaned` display their targets and require typing `YES` in an interactive terminal. Changing the privileged helper state also requires confirmation. Use `list` and `list-orphaned` to inspect candidates.

## Features
### Core
- **App Uninstall • Orphaned File Search • Development Environment Manager • File Search • App Lipo • PKG Manager • Plugin Manager • Services Manager • Apps Updater**
- Drag/drop apps, CLI support, and deep link automation [view](https://github.com/alienator88/Pearcleaner/wiki/Deep-Link-Guide)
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

## Screenshots

<img src="https://github.com/user-attachments/assets/5095d30c-3665-4b24-bf00-756baac59026" align="left" width="400" />
<img src="https://github.com/user-attachments/assets/e9841914-613e-4206-b0bd-07963bf27507" align="center" width="400" />
<p></p>
<img src="https://github.com/user-attachments/assets/c35258c2-2886-412c-a4c4-3c5e343e7a2c" align="left" width="400" />
<img src="https://github.com/user-attachments/assets/e6253ce4-b1e4-4851-a2c2-46b1f1e128cb" align="center" width="400" />


## Issues
For a problem specific to this fork, include your macOS version, Xcode version, and steps to reproduce it in a [pull request](https://github.com/deemoun/PearCleaner-Refined/pulls).

## Requirements
> [!NOTE]
> - Full Disk permission to search for files
> - Privileged Helper to perform actions on system folders

This fork supports Apple Silicon Macs running macOS 27.x Golden Gate.

## Translations
If you are able to contribute to translations for the app, please see this discussion: https://github.com/alienator88/Pearcleaner/discussions/137

## License
> [!IMPORTANT]
> Pearcleaner is licensed under Apache 2.0 with [Commons Clause](https://commonsclause.com/). This means that you can do anything you'd like with the source, modify it, contribute to it, etc., but the license explicitly prohibits any form of monetization for Pearcleaner or any modified versions of it. See full license [HERE](https://github.com/alienator88/Pearcleaner/blob/main/LICENSE.md)

## Thanks

- Much appreciation to [Freemacsoft's AppCleaner](https://freemacsoft.net/appcleaner/) and [Sun Knudsen's app-cleaner script](https://github.com/sunknudsen/guides/tree/main/archive/how-to-clean-uninstall-macos-apps-using-appcleaner-open-source-alternative) for the inspiration
- [DharsanB](https://github.com/dharsanb) for sponsoring the upstream author’s Apple Developer account

## Other apps by the upstream author

[Pearcleaner](https://github.com/alienator88/Pearcleaner) - An opensource app cleaner with privacy in mind

[Sentinel](https://github.com/alienator88/Sentinel) - A GUI for controlling gatekeeper status on your Mac

[Viz](https://github.com/alienator88/Viz) - Utility for extracting text from images, videos, qr/barcodes

[PearHID](https://github.com/alienator88/PearHID) - Remap your macOS keyboard with a simple SwiftUI frontend
