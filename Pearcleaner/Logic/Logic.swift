//
//  Logic.swift
//  Pearcleaner
//
//  Created by Alin Lupascu on 10/31/23.
//

// Modified for the independent Refined fork.
import AlinFoundation
import Darwin
import Foundation
import ServiceManagement
import SwiftUI
import UniformTypeIdentifiers

// MARK: - String Sorting Extension

extension String {
    /// Returns a normalized sort key that handles Chinese characters via pinyin transformation
    /// Only applies expensive transformation when CJK characters are detected
    var sortKey: String {
        // Check if string contains CJK characters
        let containsCJK = self.unicodeScalars.contains { scalar in
            (0x4E00...0x9FFF).contains(scalar.value) ||  // CJK Unified Ideographs
            (0x3400...0x4DBF).contains(scalar.value) ||  // CJK Extension A
            (0x20000...0x2A6DF).contains(scalar.value)   // CJK Extension B
        }

        if containsCJK {
            // Apply pinyin transformation for Chinese characters
            let latin = self.applyingTransform(.toLatin, reverse: false) ?? self
            let noTone = latin.applyingTransform(.stripDiacritics, reverse: false) ?? latin
            return noTone.lowercased()
        } else {
            // Fast path for non-CJK strings
            return self.lowercased()
        }
    }
}

/// Creates optimally-sized chunks for parallel processing based on system capabilities
/// - Parameters:
///   - array: The array to chunk
///   - minChunkSize: Minimum size per chunk (default: 10)
///   - maxChunkSize: Maximum size per chunk (default: 50)
/// - Returns: Array of chunks optimized for the current system
func createOptimalChunks<T>(from array: [T], minChunkSize: Int = 10, maxChunkSize: Int = 50) -> [[T]] {
    let coreCount = ProcessInfo.processInfo.activeProcessorCount
    let chunkSize = min(max(array.count / coreCount, minChunkSize), maxChunkSize)
    return array.chunked(into: chunkSize)
}

/// Flush bundle caches for the given app paths to ensure fresh version info
/// - Parameter apps: Array of AppInfo objects whose bundles should have caches flushed
/// - Discussion: (NS)Bundle caches Info.plist data. After app updates, old version info may be
///               returned. Flushing the cache using private API ensures current data is read.
func flushBundleCaches(for apps: [AppInfo]) {
    for app in apps {
        autoreleasepool {
            guard let bundle = Bundle(url: app.path) else { return }
            if let bundleRef = CFBundleCreate(nil, bundle.bundleURL as CFURL) {
                _CFBundleFlushBundleCaches(bundleRef)
            }
        }
    }
}

/// Flush bundle cache for a specific path (without requiring AppInfo object)
/// Used when loading newly installed apps where bundle cache might be stale
func flushBundleCache(for path: URL) {
    autoreleasepool {
        if let bundleRef = CFBundleCreate(nil, path as CFURL) {
            _CFBundleFlushBundleCaches(bundleRef)
        }
    }
}

/// Load apps from specified folder paths and update AppState
/// This is the main entry point for loading/refreshing apps
/// Apps stream into AppState.shared.sortedApps progressively as chunks complete
/// - Parameter useStreaming: If true, uses two-phase streaming (fast initial load). If false, loads full AppInfo immediately.
func loadApps(folderPaths: [String], useStreaming: Bool = false) {
    // Clear array immediately before loading
    Task { @MainActor in
        AppState.shared.sortedApps = []
    }

    DispatchQueue.global(qos: .userInitiated).async {
        // getSortedApps now streams results to AppState.shared.sortedApps (or returns full array if not streaming)
        let apps = getSortedApps(paths: folderPaths, useStreaming: useStreaming)

        // If not streaming, update AppState with sorted results
        if !useStreaming {
            Task { @MainActor in
                AppState.shared.sortedApps = apps
            }
        }

        Task { @MainActor in
            AppState.shared.restoreZombieAssociations()
        }
    }
}

// Awaitable version that waits for apps to finish loading
// Note: With streaming, this still clears and starts loading but doesn't wait for completion
func loadAppsAsync(folderPaths: [String], useStreaming: Bool = false) async {
    // Clear array immediately before loading
    await MainActor.run {
        AppState.shared.sortedApps = []
    }

    // Load apps on background thread (streams results or returns full array)
    let apps = await Task.detached(priority: .userInitiated) {
        getSortedApps(paths: folderPaths, useStreaming: useStreaming)
    }.value

    // If not streaming, update AppState with sorted results
    if !useStreaming {
        await MainActor.run {
            AppState.shared.sortedApps = apps
        }
    }

    // Update AppState on MainActor
    await MainActor.run {
        AppState.shared.restoreZombieAssociations()
    }
}


// Get all apps from /Applications and ~/Applications
/// - Parameter useStreaming: If true, uses two-phase streaming (AppInfoMini → full AppInfo). If false, loads full AppInfo immediately.
/// - Returns: Array of AppInfo. Empty if streaming (results delivered via AppState updates), populated if not streaming.
func getSortedApps(paths: [String], useStreaming: Bool = false) -> [AppInfo] {
    @AppStorage("settings.updater.loadOnStartup") var loadUpdatesOnStartup: Bool = false

    let fileManager = FileManager.default
    var apps: [URL] = []

    func collectAppPaths(at directoryPath: String) {
        let queue = DispatchQueue(label: "com.deemoun.PearCleanerRefined.filetree", qos: .userInitiated, attributes: .concurrent)
        let group = DispatchGroup()
        let appsQueue = DispatchQueue(label: "com.deemoun.PearCleanerRefined.apps.collection")

        func collectAppPathsParallel(at directoryPath: String) {
            do {
                let appURLs = try fileManager.contentsOfDirectory(
                    at: URL(fileURLWithPath: directoryPath),
                    includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey],
                    options: [])

                var foundApps: [URL] = []
                var subdirectories: [URL] = []

                // Separate apps from subdirectories in one pass
                for appURL in appURLs {
                    let resourceValues = try? appURL.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
                    let isDirectory = resourceValues?.isDirectory ?? false
                    let isSymlink = resourceValues?.isSymbolicLink ?? false

                    if appURL.pathExtension == "app" && !isRestricted(atPath: appURL) && !isSymlink {
                        foundApps.append(appURL)
                    } else if isDirectory && !isSymlink {
                        subdirectories.append(appURL)
                    }
                }

                // Add found apps to the main collection
                if !foundApps.isEmpty {
                    appsQueue.sync {
                        apps.append(contentsOf: foundApps)
                    }
                }

                // Process subdirectories in parallel
                for subdirectory in subdirectories {
                    group.enter()
                    queue.async {
                        collectAppPathsParallel(at: subdirectory.path)
                        group.leave()
                    }
                }

            } catch {
                printOS("Error: \(error)")
            }
        }

        // Start the parallel collection
        group.enter()
        queue.async {
            collectAppPathsParallel(at: directoryPath)
            group.leave()
        }

        group.wait()
    }

    // Collect system applications
    paths.forEach { path in
        if fileManager.fileExists(atPath: path) {
            collectAppPaths(at: path)
        }
    }

    // === DEBUG: Duplicate AppCleaner for testing high app counts ===
#if DEBUG
//    if let appCleanerURL = apps.first(where: { $0.lastPathComponent == "AppCleaner.app" }) {
//        print("🧪 TEST MODE: Duplicating AppCleaner 150 times for stress testing")
//        // Simply add the same URL 150 times - they'll get unique UUIDs but share metadata
//        for _ in 1...150 {
//            apps.append(appCleanerURL)
//        }
//        print("🧪 Total apps after duplication: \(apps.count)")
//    }
#endif
    // === END DEBUG ===

    // Convert collected paths to string format for metadata query
    let combinedPaths = apps.map { $0.path }

    // Get metadata for all collected app paths
    var metadataDictionary: [String: [String: Any]] = [:]

    if let metadata = getMDLSMetadata(for: combinedPaths) {
        metadataDictionary = metadata
    }

    if useStreaming {
        // === STREAMING MODE: Two-phase streaming for fast initial load ===
        // === PHASE 1: Stream AppInfoMini as chunks complete (progressive loading) ===
        Task.detached(priority: .userInitiated) {
            let chunks = createOptimalChunks(from: apps, minChunkSize: 10, maxChunkSize: 40)
            let queue = DispatchQueue(label: "com.deemoun.PearCleanerRefined.appinfo.mini", qos: .userInitiated, attributes: .concurrent)
            let group = DispatchGroup()

            var allMiniInfos: [AppInfoMini] = []
            let resultsQueue = DispatchQueue(label: "com.deemoun.PearCleanerRefined.appinfo.mini.results")

            for chunk in chunks {
                group.enter()
                queue.async {
                    autoreleasepool {
                        let chunkMiniInfos: [AppInfoMini] = chunk.compactMap { appURL in
                            autoreleasepool {
                                let appPath = appURL.path

                                // Use mini version for fast initial load
                                if let appMetadata = metadataDictionary[appPath] {
                                    return MetadataAppInfoFetcher.getAppInfoMini(fromMetadata: appMetadata, atPath: appURL)
                                } else {
                                    // Fallback to full version if no metadata
                                    return AppInfoFetcher.getAppInfo(atPath: appURL)?.toMini()
                                }
                            }
                        }

                        resultsQueue.sync {
                            allMiniInfos.append(contentsOf: chunkMiniInfos)
                        }

                        // Stream to UI as each chunk completes
                        let currentBatch = chunkMiniInfos.map { $0.toAppInfo() }
                        Task { @MainActor in
                            AppState.shared.sortedApps.append(contentsOf: currentBatch)
                            // Sort after each addition to maintain alphabetical order
                            AppState.shared.sortedApps.sort { $0.appName.sortKey < $1.appName.sortKey }
                        }
                    }
                    group.leave()
                }
            }

            // Wait for all chunks to complete before launching Phase 2
            group.notify(queue: DispatchQueue.global(qos: .utility)) {
                // === PHASE 2: Background upgrade to full AppInfo (expensive operations) ===
                for mini in allMiniInfos {
                    autoreleasepool {
                        // Upgrade mini to full AppInfo with all expensive properties
                        let fullAppInfo = MetadataAppInfoFetcher.upgradeToFullAppInfo(mini: mini)

                        // Update sorted array on main thread using path as stable identifier
                        Task { @MainActor in
                            if let targetIndex = AppState.shared.sortedApps.firstIndex(where: { $0.path == mini.path }) {
                                AppState.shared.sortedApps[targetIndex] = fullAppInfo
                            }
                        }
                    }
                }

                // Notify that all apps are fully loaded with complete AppInfo (if setting enabled)
                Task { @MainActor in
                    let loadOnStartup = UserDefaults.standard.object(forKey: "settings.updater.loadOnStartup") as? Bool ?? false
                    if loadOnStartup {
                        NotificationCenter.default.post(name: NSNotification.Name("AllAppsFullyLoaded"), object: nil)
                    }
                }
            }
        }

        // Return empty array - results will stream in via AppState updates
        return []
    } else {
        // === FULL MODE: Load complete AppInfo immediately (for Updater, post-uninstall, etc.) ===
        let chunks = createOptimalChunks(from: apps, minChunkSize: 10, maxChunkSize: 40)
        let queue = DispatchQueue(label: "com.deemoun.PearCleanerRefined.appinfo.full", qos: .userInitiated, attributes: .concurrent)
        let group = DispatchGroup()

        var allFullInfos: [AppInfo] = []
        let resultsQueue = DispatchQueue(label: "com.deemoun.PearCleanerRefined.appinfo.full.results")

        for chunk in chunks {
            group.enter()
            queue.async {
                autoreleasepool {
                    let chunkFullInfos: [AppInfo] = chunk.compactMap { appURL in
                        autoreleasepool {
                            let appPath = appURL.path

                            // Load full AppInfo with all expensive properties
                            if let appMetadata = metadataDictionary[appPath],
                               let mini = MetadataAppInfoFetcher.getAppInfoMini(fromMetadata: appMetadata, atPath: appURL) {
                                return MetadataAppInfoFetcher.upgradeToFullAppInfo(mini: mini)
                            } else {
                                // Fallback to direct full version
                                return AppInfoFetcher.getAppInfo(atPath: appURL)
                            }
                        }
                    }

                    resultsQueue.sync {
                        allFullInfos.append(contentsOf: chunkFullInfos)
                    }
                }
                group.leave()
            }
        }

        group.wait()

        // Notify that all apps are fully loaded (if setting enabled)
        Task { @MainActor in
            if loadUpdatesOnStartup {
                NotificationCenter.default.post(name: NSNotification.Name("AllAppsFullyLoaded"), object: nil)
            }
        }

        // Sort alphabetically and return
        return allFullInfos.sorted { $0.appName.sortKey < $1.appName.sortKey }
    }
}

// Run synchronously on the caller's queue. Drain both output streams while the child runs.
func runLocalProcess(_ executable: String, arguments: [String]) -> (success: Bool, output: String) {
    let task = Process()
    task.executableURL = URL(fileURLWithPath: executable)
    task.arguments = arguments
    let pipe = Pipe()
    task.standardOutput = pipe
    task.standardError = pipe
    do {
        try task.run()
    } catch {
        return (false, error.localizedDescription)
    }
    let data = pipe.fileHandleForReading.readDataToEndOfFile()
    task.waitUntilExit()
    return (task.terminationStatus == 0, String(decoding: data, as: UTF8.self))
}

func darwinCT() -> (String, String) {
    // Locations is initialized during SwiftUI's first update. Resolve paths in-process.
    func directory(_ key: Int32) -> String {
        let size = confstr(key, nil, 0)
        guard size > 0 else { return "" }
        var buffer = [CChar](repeating: 0, count: size)
        let length = confstr(key, &buffer, size)
        guard length > 1, length <= size else { return "" }
        return FileManager.default.string(withFileSystemRepresentation: buffer, length: length - 1)
    }

    return (directory(_CS_DARWIN_USER_CACHE_DIR), directory(_CS_DARWIN_USER_TEMP_DIR))
}

func listAppSupportDirectories() -> [String] {
    let fileManager = FileManager.default
    let home = fileManager.homeDirectoryForCurrentUser
    let appSupportLocation = home.appendingPathComponent("Library/Application Support").path
    let exclusions = Set([
        "MobileSync", ".DS_Store", "Xcode", "SyncServices", "networkserviceproxy", "DiskImages",
        "CallHistoryTransactions", "App Store", "CloudDocs", "icdd", "iCloud", "Instruments",
        "AddressBook", "FaceTime", "AskPermission", "CallHistoryDB",
    ])
    let exclusionRegex = try! NSRegularExpression(pattern: "\\bcom\\.apple\\b", options: [])

    do {
        let directoryContents = try fileManager.contentsOfDirectory(atPath: appSupportLocation)

        return directoryContents.compactMap { directoryName in
            let fullPath = appSupportLocation.appending("/\(directoryName)")
            var isDirectory: ObjCBool = false

            guard fileManager.fileExists(atPath: fullPath, isDirectory: &isDirectory),
                  isDirectory.boolValue
            else {
                return nil
            }

            // Check for exclusions using regex and provided list
            let excludeByRegex =
            exclusionRegex.firstMatch(
                in: directoryName, options: [],
                range: NSRange(location: 0, length: directoryName.utf16.count)) != nil
            if exclusions.contains(directoryName) || excludeByRegex {
                return nil
            }
            return directoryName
        }
    } catch {
        printOS("Error listing AppSupport directories: \(error.localizedDescription)")
        return []
    }
}

// Load app paths on launch
func reversePreloader(
    allApps: [AppInfo], appState: AppState, locations: Locations, fsm: FolderSettingsManager,
    completion: @escaping () -> Void = {}
) {
    @AppStorage("settings.interface.animationEnabled") var animationEnabled: Bool = true

    updateOnMain {
        appState.leftoverProgress.0 = String(localized: "Finding orphaned files, please wait...")
    }
    ReversePathsSearcher(appState: appState, locations: locations, fsm: fsm)
        .reversePathsSearch {
            updateOnMain {
                //            printOS("Reverse search processed successfully")
                appState.showProgress = false
                withAnimation(Animation.easeInOut(duration: animationEnabled ? 0.35 : 0)) {
                    appState.leftoverProgress.1 = 0.0
                }
                appState.leftoverProgress.0 = String(
                    localized: "Reverse search completed successfully")
            }
            completion()
        }
}

// Load item in Files view
func showAppInFiles(
    appInfo: AppInfo, appState: AppState, locations: Locations) {
    @AppStorage("settings.interface.animationEnabled") var animationEnabled: Bool = true
    @AppStorage("settings.general.searchSensitivity") var globalSensitivityLevel: SearchSensitivityLevel = .strict

    updateOnMain {
        appState.showProgress = true
        appState.appInfo = .empty
        appState.selectedItems = []

        // Initialize per-app sensitivity from global setting if not already set
        if appState.perAppSensitivity[appInfo.path.path] == nil {
            appState.perAppSensitivity[appInfo.path.path] = globalSensitivityLevel
        }

        // Initialize the path finder and execute its search.
        AppPathFinder(appInfo: appInfo, locations: locations, appState: appState, sensitivityOverride: appState.perAppSensitivity[appInfo.path.path]).findPaths()

        appState.appInfo = appInfo

        appState.currentView = .files
    }
}

// Move files to trash using Authorization Services so it asks for user password if needed
func moveFilesToTrash(appState: AppState, at fileURLs: [URL]) -> Bool {

    let validFileURLs = filterValidFiles(fileURLs: fileURLs)  // Filter invalid files

    // Check if there are any valid files to delete
    guard !validFileURLs.isEmpty, validFileURLs.count == fileURLs.count else {
        printOS("No valid files to move to Trash.")
        return false
    }

    let result = FileManagerUndo.shared.deleteFiles(at: validFileURLs)

    return result
}

func moveFilesToTrashCLI(at fileURLs: [URL]) -> Bool {

    let validFileURLs = filterValidFiles(fileURLs: fileURLs)  // Filter invalid files

    // Check if there are any valid files to delete
    guard !validFileURLs.isEmpty, validFileURLs.count == fileURLs.count else {
        printOS("No valid files to move to Trash.")
        return false
    }

    let result = FileManagerUndo.shared.deleteFiles(at: validFileURLs, isCLI: true)

    return result
}

func filterValidFiles(fileURLs: [URL]) -> [URL] {
    let fileManager = FileManager.default
    return fileURLs.filter { url in

        // Check if file or folder exists
        guard fileManager.fileExists(atPath: url.path) else {
            printOS("Skipping \(url.path): File or folder does not exist.")
            return false
        }

        return true
    }
}

extension URL {
    var isFileLocked: Bool {
        do {
            let fileAttributes = try FileManager.default.attributesOfItem(atPath: self.path)
            if let isLocked = fileAttributes[.immutable] as? Bool {
                return isLocked
            }
        } catch {
            printOS("Error checking lock status for \(self.path): \(error)")
        }
        return false
    }
}

// Undo trash action
func undoTrash() -> Bool {
    // Check if an undo action is available
    if FileManagerUndo.shared.undoManager.canUndo {
        FileManagerUndo.shared.undoManager.undo()
        playTrashSound(undo: true)
        return true
    } else {
        printOS("Undo Trash Error: No undo action available.")
        return false
    }
}

// Reload apps list
func reloadAppsList(
    appState: AppState, fsm: FolderSettingsManager, delay: Double = 0.0,
    completion: @escaping () -> Void = {}
) {
    updateOnBackground(after: delay) {
        // Clear array before reload
        updateOnMain {
            appState.sortedApps = []
        }

        // Use non-streaming mode for reloads (needs full AppInfo immediately)
        let apps = getSortedApps(paths: fsm.folderPaths, useStreaming: false)

        // Update appState with sorted results
        updateOnMain {
            appState.sortedApps = apps
            completion()
        }
    }
}

// Process CLI // ========================================================================================================

func handleLaunchMode() {
    var arguments = CommandLine.arguments
    // Filter out arguments that break CLI commands on startup
    arguments = arguments.filter {
        !["-NSDocumentRevisionsDebugMode", "YES", "-AppleTextDirection", "NO"].contains($0)
    }

    if let langIndex = arguments.firstIndex(of: "-AppleLanguages"), langIndex + 1 < arguments.count {
        arguments.remove(at: langIndex)
        arguments.remove(at: langIndex)
    }

    // Check if any CLI command arguments are present (even if not in terminal)
    let cliCommands = ["uninstall", "uninstall-all", "remove-orphaned", "list", "list-orphaned", "helper", "search", "help"]
    let hasCLICommand = arguments.dropFirst().contains { arg in
        cliCommands.contains(arg) || arg.hasPrefix("--")
    }

    if hasCLICommand || arguments.first.map({ URL(fileURLWithPath: $0).lastPathComponent == "refined" }) == true {
        let locations = Locations()
        let fsm = FolderSettingsManager()
        PearCLI.setupDependencies(locations: locations, fsm: fsm)
        do {
            // Drop the program name as to not interfere with argument parsing
            let args = Array(arguments.dropFirst())
            var command = try PearCLI.parseAsRoot(args)

            // Run the command if no errors in parsing were caught
            try command.run()
        } catch {
            PearCLI.exit(withError: error)  // Cli exit
        }
    }

}

// MARK: - Translation Pruning

/// Information about a language translation in an app bundle
struct LanguageInfo: Identifiable, Hashable {
    let id = UUID()
    let code: String                // e.g., "en", "es", "en-GB"
    let displayName: String         // Localized language name
    let isPreferred: Bool           // Is in user's macOS preferred languages
    let fileCount: Int              // Number of files in .lproj folder
    let lprojPaths: [URL]           // All .lproj folder paths for this language
}

/// Find all available language translations in an app bundle
/// - Parameter appBundlePath: Path to .app bundle
/// - Returns: Array of LanguageInfo for all languages found (excludes Base.lproj)
func findAvailableLanguages(in appBundlePath: String) async -> [LanguageInfo] {
    let fileManager = FileManager.default

    // Find all .lproj folders in Resources, PlugIns, and Frameworks
    let searchPaths = ["Contents/Resources", "Contents/PlugIns", "Contents/Frameworks"]
    var lprojPathsByLang: [String: [URL]] = [:]

    for searchPath in searchPaths {
        let fullSearchPath = URL(fileURLWithPath: appBundlePath).appendingPathComponent(searchPath)
        guard fileManager.fileExists(atPath: fullSearchPath.path),
              let enumerator = fileManager.enumerator(at: fullSearchPath, includingPropertiesForKeys: [.isDirectoryKey], options: [.skipsHiddenFiles]) else { continue }

        while let fileURL = enumerator.nextObject() as? URL {
            if fileURL.pathExtension == "lproj" {
                let langCode = fileURL.deletingPathExtension().lastPathComponent
                // Skip Base.lproj - never removable
                if langCode != "Base" {
                    lprojPathsByLang[langCode, default: []].append(fileURL)
                }
            }
        }
    }

    guard !lprojPathsByLang.isEmpty else { return [] }

    // Get user's preferred language codes (e.g., ["en-US", "fr-FR"])
    let preferredLanguages = Locale.preferredLanguages

    // Extract full language codes and base codes separately
    let preferredFullCodes = Set(preferredLanguages)  // e.g., ["en-US", "fr-FR"]
    let preferredBaseCodes = Set(preferredLanguages.map { String($0.prefix(2)) })  // e.g., ["en", "fr"]

    // Check if user has region-specific preferences (e.g., "en-US" vs just "en")
    let hasRegionalPreferences = preferredLanguages.contains { $0.contains("-") }

    // Build LanguageInfo for each language
    var languages: [LanguageInfo] = []

    for (langCode, paths) in lprojPathsByLang {
        // Get base language code (e.g., "en" from "en-GB")
        let baseLangCode = String(langCode.prefix(2))

        // Check if this is a preferred language
        // Keep if:
        // 1. Exact match with user's preferred language (e.g., "en-US" matches "en-US")
        // 2. Base language with no region specifier (e.g., "en" when user has "en-US")
        // 3. User has base-only preference (e.g., user has "en", keep all "en*" variants)
        let isPreferred: Bool
        if preferredFullCodes.contains(langCode) {
            // Exact match (e.g., user has "en-US", language is "en-US")
            isPreferred = true
        } else if !langCode.contains("-") && preferredBaseCodes.contains(langCode) {
            // Base language without region (e.g., "en" when user has "en-US")
            isPreferred = true
        } else if !hasRegionalPreferences && preferredBaseCodes.contains(baseLangCode) {
            // User has base-only preference (e.g., user has "en", keep all "en*")
            isPreferred = true
        } else {
            isPreferred = false
        }

        // Count files in first .lproj folder (representative)
        let fileCount = (try? fileManager.contentsOfDirectory(atPath: paths[0].path))?.count ?? 0

        // Get localized display name
        let displayName = Locale.current.localizedString(forLanguageCode: langCode) ?? langCode

        languages.append(LanguageInfo(
            code: langCode,
            displayName: displayName,
            isPreferred: isPreferred,
            fileCount: fileCount,
            lprojPaths: paths
        ))
    }

    // Sort: preferred first, then alphabetically
    return languages.sorted { first, second in
        if first.isPreferred != second.isPreferred {
            return first.isPreferred
        }
        return first.displayName.localizedCaseInsensitiveCompare(second.displayName) == .orderedAscending
    }
}

/// Remove translation files manually based on user selection
/// - Parameter languagesToRemove: Array of LanguageInfo objects to remove
func pruneLanguagesManual(languagesToRemove: [LanguageInfo]) async throws {
    guard !languagesToRemove.isEmpty else { return }

    // Flatten all lproj paths from all languages
    let lprojsToRemove = languagesToRemove.flatMap { $0.lprojPaths }

    // Get app name from AppState (always available since pruning is from selected app)
    let appName = AppState.shared.appInfo.appName

    // Use FileManagerUndo which automatically handles:
    // - Protected/system-owned files via privileged helper
    // - Bundled trash organization
    // - Undo support
    let bundleName = "\(appName) - Translations"
    let success = FileManagerUndo.shared.deleteFiles(at: lprojsToRemove, bundleName: bundleName)

    if !success {
        throw NSError(
            domain: "com.deemoun.PearCleanerRefined.prune",
            code: 1,
            userInfo: [NSLocalizedDescriptionKey: "Failed to remove translation files."]
        )
    }
}

// Remove translations that are not in use (AUTO mode - keeps user's macOS preferred languages)
/// - Parameters:
///   - appBundlePath: Path to .app bundle
///   - showAlert: Whether to show success alert (default: false for silent background operation)
func pruneLanguages(in appBundlePath: String, showAlert: Bool = false) async throws {
    // Use helper to get all languages with URLs and preferred status
    let allLanguages = await findAvailableLanguages(in: appBundlePath)
    guard !allLanguages.isEmpty else { return }

    // Filter to non-preferred languages (auto-prune keeps only preferred)
    var languagesToRemove = allLanguages.filter { !$0.isPreferred }

    // If no preferred languages found, keep English as fallback
    if allLanguages.allSatisfy({ !$0.isPreferred }) {
        // None are preferred - keep English if it exists, remove all others
        languagesToRemove = allLanguages.filter { language in
            !language.code.hasPrefix("en")
        }
    }

    // If we're removing everything, keep English as absolute fallback
    if languagesToRemove.count == allLanguages.count {
        if let english = allLanguages.first(where: { $0.code.hasPrefix("en") }) {
            languagesToRemove.removeAll { $0.code == english.code }
        }
    }

    // Delegate to manual prune (reuses same deletion logic)
    try await pruneLanguagesManual(languagesToRemove: languagesToRemove)

    // Show success alert if requested (for UI-triggered pruning)
    if showAlert {
        let removedCount = languagesToRemove.count
        let keptCount = allLanguages.count - removedCount
        await MainActor.run {
            showCustomAlert(
                title: "Translations Pruned",
                message: "Successfully removed \(removedCount) language\(removedCount == 1 ? "" : "s"). Kept \(keptCount) language\(keptCount == 1 ? "" : "s").",
                style: .informational
            )
        }
    }
}

// Print list of files locally
func saveURLsToFile(appState: AppState, copy: Bool = false) {
    let urls = Set(appState.selectedItems)

    if copy {
        let homeDirectory = FileManager.default.homeDirectoryForCurrentUser.path
        var fileContent = ""
        let sortedUrls = urls.sorted { $0.path < $1.path }

        for url in sortedUrls {
            let pathWithTilde = url.path.replacingOccurrences(of: homeDirectory, with: "~")
            fileContent += "\(pathWithTilde)\n"
        }
        copyToClipboard(fileContent)
    } else {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.prompt = "Select Folder"

        if panel.runModal() == .OK, let selectedFolder = panel.url {
            let filePath = selectedFolder.appendingPathComponent(
                "Export-\(appState.appInfo.appName)(v\(appState.appInfo.appVersion)).txt")
            let homeDirectory = FileManager.default.homeDirectoryForCurrentUser.path
            var fileContent = ""
            let sortedUrls = urls.sorted { $0.path < $1.path }

            for url in sortedUrls {
                let pathWithTilde = url.path.replacingOccurrences(of: homeDirectory, with: "~")
                fileContent += "\(pathWithTilde)\n"
            }

            do {
                try fileContent.write(to: filePath, atomically: true, encoding: .utf8)
                printOS("File saved successfully at \(filePath.path)")
                // Open Finder and select the file
                NSWorkspace.shared.selectFile(
                    filePath.path,
                    inFileViewerRootedAtPath: filePath.deletingLastPathComponent().path)
            } catch {
                printOS("Error saving file: \(error)")
            }

        } else {
            printOS("Folder selection was canceled.")
        }
    }

}

/// Export debug information to a file with conditional content based on app context
func exportDebugInfo(appState: AppState) {
    let panel = NSOpenPanel()
    panel.canChooseFiles = false
    panel.canChooseDirectories = true
    panel.allowsMultipleSelection = false
    panel.prompt = "Select Folder"

    if panel.runModal() == .OK, let selectedFolder = panel.url {
        // Determine filename based on context
        let filename: String
        if appState.currentView == .files && !appState.appInfo.bundleIdentifier.isEmpty {
            // App-specific debug
            filename = "Debug-\(appState.appInfo.appName)(v\(appState.appInfo.appVersion)).txt"
        } else {
            // System-only debug
            let dateFormatter = DateFormatter()
            dateFormatter.dateFormat = "yyyy-MM-dd_HH-mm-ss"
            let timestamp = dateFormatter.string(from: Date())
            filename = "RefinedDiagnostics-\(timestamp).txt"
        }

        let filePath = selectedFolder.appendingPathComponent(filename)

        // Generate debug content based on context
        let debugContent: String
        if appState.currentView == .files && !appState.appInfo.bundleIdentifier.isEmpty {
            // Full debug: AppInfo + System
            debugContent = appState.appInfo.getDebugString() + "\n" + getSystemDebugString()
        } else {
            // System-only debug
            debugContent = getSystemDebugString()
        }

        do {
            try debugContent.write(to: filePath, atomically: true, encoding: .utf8)
            printOS("Debug info saved successfully at \(filePath.path)")
            // Open Finder and select the file
            NSWorkspace.shared.selectFile(
                filePath.path,
                inFileViewerRootedAtPath: filePath.deletingLastPathComponent().path)
        } catch {
            printOS("Error saving debug info: \(error)")
        }
    } else {
        printOS("Folder selection was canceled.")
    }
}

func exportUpdaterDebugInfo() {
    let panel = NSOpenPanel()
    panel.canChooseFiles = false
    panel.canChooseDirectories = true
    panel.allowsMultipleSelection = false
    panel.prompt = "Select Folder"

    if panel.runModal() == .OK, let selectedFolder = panel.url {
        let dateFormatter = DateFormatter()
        dateFormatter.dateFormat = "yyyy-MM-dd_HH-mm-ss"
        let timestamp = dateFormatter.string(from: Date())
        let filename = "UpdaterDebugLog-\(timestamp).txt"
        let filePath = selectedFolder.appendingPathComponent(filename)

        let systemInfo = getSystemDebugString()
        let updaterLogs = UpdaterDebugLogger.shared.generateDebugReport()
        let debugContent = systemInfo + "\n\n" + updaterLogs

        do {
            try debugContent.write(to: filePath, atomically: true, encoding: .utf8)
            printOS("Updater debug log saved successfully at \(filePath.path)")
            // Open Finder and select the file
            NSWorkspace.shared.selectFile(
                filePath.path,
                inFileViewerRootedAtPath: filePath.deletingLastPathComponent().path)
            // Clear logs after successful export
            UpdaterDebugLogger.shared.clearLogs()
        } catch {
            printOS("Error saving updater debug log: \(error)")
        }
    } else {
        printOS("Folder selection was canceled.")
    }
}


// Remove app from cache
func removeApp(appState: AppState, withPath path: URL) async {
    await MainActor.run {

        // Remove from sortedApps if found
        if let index = appState.sortedApps.firstIndex(where: { $0.path == path }) {
            appState.sortedApps.remove(at: index)
        }
    }
}

// --- Remove bundle(s) from menubar items by patching the inner binary blob only ---
//func removeBundles(_ bundleIDs: [String]) throws {
//    let plistPath = NSHomeDirectory() + "/Library/Group Containers/group.com.apple.controlcenter/Library/Preferences/group.com.apple.controlcenter.plist"
//    let plistURL = URL(fileURLWithPath: plistPath)
//
//    // Load outer plist and inner blob
//    let outerData = try Data(contentsOf: plistURL)
//    var outerFormat: PropertyListSerialization.PropertyListFormat = .binary
//    guard var outerPlist = try PropertyListSerialization.propertyList(from: outerData,
//                                                                      options: .mutableContainersAndLeaves,
//                                                                      format: &outerFormat) as? [String: Any],
//          let trackedBlob = outerPlist["trackedApplications"] as? Data else {
//        throw NSError(domain: "PlistError", code: 1,
//                      userInfo: [NSLocalizedDescriptionKey: "Invalid plist structure"])
//    }
//
//    // Decode trackedApplications
//    var innerFormat: PropertyListSerialization.PropertyListFormat = .binary
//    guard var innerList = try PropertyListSerialization.propertyList(from: trackedBlob,
//                                                                     options: .mutableContainersAndLeaves,
//                                                                     format: &innerFormat) as? [[String: Any]] else {
//        throw NSError(domain: "PlistError", code: 2,
//                      userInfo: [NSLocalizedDescriptionKey: "Invalid inner plist structure"])
//    }
//
//    // Remove any entries with a matching bundle at any level
//    innerList.removeAll { entry in
//        // Top-level bundle
//        if let bundle = (entry["bundle"] as? [String: Any])?["_0"] as? String {
//            if bundleIDs.contains(where: { bundle.caseInsensitiveCompare($0) == .orderedSame }) {
//                return true
//            }
//        }
//        // Nested bundle under location -> menuItemLocations
//        if let location = entry["location"] as? [String: Any],
//           let menuItems = location["menuItemLocations"] as? [[String: Any]] {
//            for menuItem in menuItems {
//                if let bundle = (menuItem["bundle"] as? [String: Any])?["_0"] as? String {
//                    if bundleIDs.contains(where: { bundle.caseInsensitiveCompare($0) == .orderedSame }) {
//                        return true
//                    }
//                }
//            }
//        }
//        return false
//    }
//
//    // Re-encode and save
//    let newTrackedBlob = try PropertyListSerialization.data(fromPropertyList: innerList,
//                                                            format: .binary,
//                                                            options: 0)
//    outerPlist["trackedApplications"] = newTrackedBlob
//    let newOuterData = try PropertyListSerialization.data(fromPropertyList: outerPlist,
//                                                          format: .binary,
//                                                          options: 0)
//    try newOuterData.write(to: plistURL, options: .atomic)
//}

// --- Pearcleaner Uninstall ---
func uninstallRefined(locations: Locations) {
    let app = Bundle.main.bundleURL
    guard let target = AppInfoFetcher.getAppInfo(atPath: app) else { return }

    func review() -> [URL: [UInt64]] {
        let inventory = try? CleanupInventory.load(folders: FolderSettingsManager.shared.folderPaths, entitlements: getEntitlements)
        let ownership = AppDataOwnership(app: app, bundleID: target.bundleIdentifier, inventory: inventory)
        let finder = AppPathFinder(appInfo: target, locations: locations)
        var items: [URL: [UInt64]] = [:]
        for url in ownership.selfUninstallItems(app: app, inventory: inventory) where finder.selectionStillSafe([url]) {
            guard let attributes = try? FileManager.default.attributesOfItem(atPath: url.path),
                  let device = attributes[.systemNumber] as? NSNumber,
                  let inode = attributes[.systemFileNumber] as? NSNumber else { continue }
            items[url] = [device.uint64Value, inode.uint64Value]
        }
        return items
    }

    let reviewed = review()
    func notice(_ message: String) {
        let alert = NSAlert()
        alert.messageText = "Self-uninstall stopped"
        alert.informativeText = message
        alert.runModal()
    }
    guard reviewed[app] != nil else {
        notice("The running app could not be verified or is excluded from cleanup.")
        return
    }
    let urls = reviewed.keys.sorted { $0.path < $1.path }
    let paths = urls.map(\.path).joined(separator: "\n\n")
    guard confirmOperation("Move PearCleaner Refined to Trash?", message: "Only these items will be moved:\n\n" + paths, action: "Move to Trash") else { return }
    guard review() == reviewed else {
        notice("The files or their ownership changed. Review the list again.")
        return
    }
    guard FileManagerUndo.shared.deleteFiles(at: urls) else {
        notice("The move did not complete. Check the Trash before trying again.")
        return
    }
    launchctl(load: false)
    NSApp.terminate(nil)
}

// --- Load Plist file with SMAppService ---
func launchctl(load: Bool, completion: @escaping () -> Void = {}) {
    let service = SMAppService.agent(plistName: "com.deemoun.PearCleanerRefined.Sentinel.plist")

    if load {
        do {
            try service.register()
        } catch let error as NSError {
            printOS("Error registering RefinedSentinel: \(error)")
        }
    } else {
        do {
            try service.unregister()
        } catch let error as NSError {
            printOS("Error unregistering RefinedSentinel: \(error)")
        }
    }

    completion()
}

func createTarArchive(appState: AppState) {
    // Filter the array to include only paths under /Users/, /Applications/, or /Library/
    let allowedPaths = Array(appState.selectedItems).filter {
        $0.path.starts(with: "/Users/") || $0.path.starts(with: "/Applications/")
    }

    guard !allowedPaths.isEmpty else {
        printOS("No valid paths provided.")
        return
    }

    // Create save panel
    let savePanel = NSSavePanel()
    //    savePanel.allowedContentTypes = [.zip]
    savePanel.canCreateDirectories = true
    savePanel.showsTagField = false

    // Set default filename
    savePanel.nameFieldStringValue = "Bundle-\(appState.appInfo.appName).tar"
    savePanel.allowedContentTypes = [UTType(filenameExtension: "tar")!]

    // Show save panel
    let response = savePanel.runModal()
    guard response == .OK, let finalDestination = savePanel.url else {
        printOS("Archive export cancelled.")
        return
    }

    do {
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent(
            "Bundle-" + appState.appInfo.appName)

        // Create a temporary directory to organize the paths
        try FileManager.default.createDirectory(
            at: tempDir, withIntermediateDirectories: true, attributes: nil)

        for path in allowedPaths {
            // Compute the relative path for each file
            let relativePath: String
            if path.path.starts(with: "/Users/") {
                relativePath = String(path.path.dropFirst("/Users/".count))
            } else if path.path.starts(with: "/Applications/") {
                relativePath = "Applications/" + String(path.path.dropFirst("/Applications/".count))
            } else {
                continue
            }

            // Create subdirectories as needed in the temporary directory
            let destinationPath = tempDir.appendingPathComponent(relativePath)
            try FileManager.default.createDirectory(
                at: destinationPath.deletingLastPathComponent(), withIntermediateDirectories: true,
                attributes: nil)

            // Copy the file to the corresponding relative path in the temporary directory
            try FileManager.default.copyItem(at: path, to: destinationPath)
        }

        // Use `ditto` to create the tar archive
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
        process.arguments = [
            "-c", "-k", "--sequesterRsrc", "--keepParent", tempDir.path, finalDestination.path,
        ]

        let pipe = Pipe()
        process.standardError = pipe

        try process.run()
        process.waitUntilExit()

        // Check for process errors
        if process.terminationStatus != 0 {
            let errorData = pipe.fileHandleForReading.readDataToEndOfFile()
            let errorMessage = String(data: errorData, encoding: .utf8) ?? "Unknown error"
            throw NSError(
                domain: "com.deemoun.PearCleanerRefined.archiveExport",
                code: Int(process.terminationStatus),
                userInfo: [NSLocalizedDescriptionKey: errorMessage])
        }

        // Clean up the temporary directory
        try FileManager.default.removeItem(at: tempDir)

        printOS("Archive created successfully at \(finalDestination.path)")

    } catch {
        printOS("Error creating tar archive: \(error)")
    }
}
