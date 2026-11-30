# PearCleaner Refined 6.0.3

- Fixed the bundle signature that caused macOS to report the 6.0.2 download as damaged.
- The download is now named `PearCleaner-Refined-macOS27-arm64-unsigned.zip`. The release workflow extracts the ZIP, verifies the app’s signature, and runs the executable before attaching it to a draft release.
