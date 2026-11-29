# PearCleaner-Refined

PearCleaner-Refined is an independent fork of [Pearcleaner by alienator88](https://github.com/alienator88/Pearcleaner). Its focus is keeping Pearcleaner useful on modern Macs as macOS, Xcode, and Homebrew evolve. The first changes correct Homebrew package lookups on macOS 27 and let Xcode build the app from any checkout location.

## Build from source

Install the full Xcode app and open it once to finish setup. The steps below use Xcode installed in `/Applications`. The first build needs internet access to fetch the project's pinned Swift packages.

```sh
git clone https://github.com/deemoun/PearCleaner-Refined.git
cd PearCleaner-Refined
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
xcodebuild -project Pearcleaner.xcodeproj \
  -scheme 'Pearcleaner Release' -configuration Release \
  -derivedDataPath build -onlyUsePackageVersionsFromResolvedFile \
  CODE_SIGNING_ALLOWED=NO clean build
```

The unsigned app is at `build/Build/Products/Release/Pearcleaner.app`. To check that the executable starts:

```sh
./build/Build/Products/Release/Pearcleaner.app/Contents/MacOS/Pearcleaner --help
```

The release build, command-line startup, and Homebrew version lookup have been verified on macOS 27.2.1 with Xcode 27.2. Finder integration, the privileged helper, and end-to-end package removal still need runtime testing.

## Features
### Core
- **App Uninstall • Orphaned File Search • Development Environment Manager • File Search • Homebrew Manager • App Lipo • PKG Manager • Plugin Manager • Services Manager • Apps Updater** 
- Drag/drop apps, CLI support, and deep link automation [view](https://github.com/alienator88/Pearcleaner/wiki/Deep-Link-Guide)
- List or Grid view with badges for web/iOS apps
- Finder Extension for right-click uninstall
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

Upstream lists the following platform support. The fork’s macOS 27 checks are described above.

| macOS Version | Codename | Supported |
|---------------|----------|-----------|
| 13.x          | Ventura  | ✅        |
| 14.x          | Sonoma   | ✅        |
| 15.x          | Sequoia  | ✅        |
| 26.x          | Tahoe    | ✅        |
| TBD           | Beta     | ❌        |
> Versions prior to macOS 13.0 are not supported due to missing Swift/SwiftUI APIs required by the app.

## Upstream downloads

To install the original app, use the [upstream releases](https://github.com/alienator88/Pearcleaner/releases) or `brew install --cask pearcleaner`. For PearCleaner-Refined, follow the [build instructions](#build-from-source).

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
