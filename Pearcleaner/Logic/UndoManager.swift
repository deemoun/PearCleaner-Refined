//
//  UndoManager.swift
//  Pearcleaner
//
//  Created by Alin Lupascu on 2/24/25.
//

import Foundation
import SwiftUI
import AlinFoundation

class FileManagerUndo {
    // MARK: - Singleton Instance
    static let shared = FileManagerUndo()

    // Private initializer to enforce singleton pattern
    private init() {}

    // NSUndoManager instance to handle undo/redo actions
    let undoManager = UndoManager()

    // MARK: - Path Validation
    /// Validates that a path is safe to delete (not a critical system path or app folder)
    private func validatePath(_ path: String) -> Bool {
        // Normalize path
        let normalizedPath = URL(fileURLWithPath: path).standardizedFileURL.path

        // Block empty paths
        guard !normalizedPath.trimmingCharacters(in: .whitespaces).isEmpty else {
            printOS("⚠️ Blocked deletion: Empty path")
            return false
        }

        // Combine critical system paths + user app folder paths into single set
        let criticalSystemPaths = [
            "/",
            "/Applications",
            "/Library",
            "/System",
            "/usr",
            "/bin",
            "/sbin",
            "/etc",
            "/var",
            "/private",
            "/opt",
            NSHomeDirectory()
        ]

        let userAppPaths = FolderSettingsManager.shared.folderPaths
        let blockedPaths = Set(criticalSystemPaths + userAppPaths)

        // Block if path exactly matches any blocked path
        if blockedPaths.contains(normalizedPath) {
            printOS("⚠️ Blocked deletion: Protected path '\(normalizedPath)'")
            return false
        }

        return true
    }

    private func quotedPath(_ path: String) -> String {
        "'" + path.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }

    func deleteFiles(at urls: [URL], isCLI: Bool = false, bundleName: String? = nil) -> Bool {
        // Filter out invalid/dangerous paths before deletion
        let validURLs = urls.filter { validatePath($0.path) && !CleanupSafety.protected($0) && FileManager.default.fileExists(atPath: $0.path) }

        // If no valid paths remain, return early
        guard !validURLs.isEmpty, validURLs.count == urls.count else {
            printOS("Trash cancelled: a selected path is missing or protected.")
            return false
        }

        let trashPath = (NSHomeDirectory() as NSString).appendingPathComponent(".Trash")
        let dispatchSemaphore = DispatchSemaphore(value: 0)  // Semaphore to make it synchronous
        var finalStatus = false  // Store the final success/failure status

        var tempFilePairs: [(trashURL: URL, originalURL: URL)] = []
        var seenFileNames: [String: Int] = [:]

        let hasProtectedFiles = validURLs.contains { $0.isFileLocked || $0.isProtected || $0.deletingLastPathComponent().isProtected }

        // Create bundle folder name with app name and timestamp
        let dateFormatter = DateFormatter()
        dateFormatter.dateFormat = "yyyy-MM-dd_HH-mm-ss"
        let timestamp = dateFormatter.string(from: Date())

        let folderName: String
        if let customBundleName = bundleName {
            folderName = customBundleName
        } else if !AppState.shared.appInfo.appName.isEmpty {
            folderName = AppState.shared.appInfo.appName
        } else {
            // Fallback for plugins: use the first file's name or "Mixed Files"
            if let firstFile = validURLs.first {
                folderName = firstFile.deletingPathExtension().lastPathComponent
            } else {
                folderName = "Mixed Files"
            }
        }

        let safeName = folderName.replacingOccurrences(of: "/", with: "-")
        let bundleFolderName = "\(safeName)_\(timestamp)_\(UUID().uuidString)"
        let bundleFolderPath = (trashPath as NSString).appendingPathComponent(bundleFolderName)
        let bundleFolderURL = URL(fileURLWithPath: bundleFolderPath)

        // Create the bundle folder first
        let createFolderCommand = "/bin/mkdir \(quotedPath(bundleFolderPath))"

        let mvCommands = validURLs.map { file -> String in
            let baseName = file.lastPathComponent
            var count = seenFileNames[baseName] ?? 0
            var finalName = baseName

            // Check for duplicate names within the bundle folder
            repeat {
                if count > 0 {
                    finalName = "\(baseName)-\(count)"
                }
                count += 1
            } while FileManager.default.fileExists(atPath: (bundleFolderPath as NSString).appendingPathComponent(finalName))

            seenFileNames[baseName] = count

            let destinationURL = bundleFolderURL.appendingPathComponent(finalName)
            tempFilePairs.append((trashURL: destinationURL, originalURL: file))

            let source = quotedPath(file.path)
            let destination = quotedPath(destinationURL.path)
            let unlock = file.isFileLocked ? "/usr/bin/chflags nouchg " + source + " && " : ""
            return unlock + "/bin/mv \(source) \(destination)"
        }.joined(separator: " && ")

        // The authorization dialog can stay open while files are renamed or replaced.
        // Check every identity again inside the authorized batch before its first write.
        var checks: [String] = []
        for file in validURLs {
            guard let attributes = try? FileManager.default.attributesOfItem(atPath: file.path),
                  let device = attributes[.systemNumber] as? NSNumber,
                  let inode = attributes[.systemFileNumber] as? NSNumber else { return false }
            checks.append("[ \"$(/usr/bin/stat -f '%d:%i' " + quotedPath(file.path) + ")\" = " + quotedPath(device.stringValue + ":" + inode.stringValue) + " ]")
        }
        let finalCommands = (checks + [createFolderCommand, mvCommands]).joined(separator: " && ")
        let filePairs = tempFilePairs

        if executeFileCommands(finalCommands, isCLI: isCLI, hasProtectedFiles: hasProtectedFiles) {
            undoManager.registerUndo(withTarget: self) { target in
                let result = target.restoreFiles(filePairs: filePairs)
                if !result {
                    printOS("Trash Error: Could not restore files.")
                }
            }
            undoManager.setActionName("Delete File")

            // Record in persistent history
            Task { @MainActor in
                UndoHistoryManager.shared.addRecord(
                    appName: folderName,
                    bundleFolderPath: bundleFolderPath,
                    filePairs: filePairs.map { ($0.originalURL.path, $0.trashURL.path) }
                )
            }

            // Play trash sound after successful deletion
            if !isCLI {
                playTrashSound()
            }

            finalStatus = true
        } else {
            //            printOS("Trash Error: \(isCLI ? "Could not run commands directly with sudo." : "Could not perform privileged commands.")")
            updateOnMain {
                AppState.shared.trashError = true
            }
            finalStatus = false
        }

        dispatchSemaphore.signal()

        dispatchSemaphore.wait()
        return finalStatus
    }

    func restoreFiles(filePairs: [(trashURL: URL, originalURL: URL)], isCLI: Bool = false) -> Bool {
        let dispatchSemaphore = DispatchSemaphore(value: 0)
        var finalStatus = true

        let hasProtectedFiles = filePairs.contains {
            $0.originalURL.deletingLastPathComponent().isProtected
        }

        let commands = filePairs.map {
            let source = quotedPath($0.trashURL.path)
            let destination = quotedPath($0.originalURL.path)
            return "/bin/mv \(source) \(destination)"
        }.joined(separator: " && ")

        // Determine the bundle folder to clean up after restore
        var bundleFolderToRemove: String? = nil
        if let firstFilePair = filePairs.first {
            let bundleFolder = firstFilePair.trashURL.deletingLastPathComponent()
            // Only remove if it looks like our generated bundle folder (contains underscore for timestamp)
            if bundleFolder.lastPathComponent.contains("_") {
                bundleFolderToRemove = bundleFolder.path
            }
        }

        // Add bundle folder cleanup command if we have one to remove
        let finalCommands = if let bundleFolder = bundleFolderToRemove {
            "\(commands) && /bin/rmdir \(quotedPath(bundleFolder))"
        } else {
            commands
        }

        if executeFileCommands(finalCommands, isCLI: isCLI, hasProtectedFiles: hasProtectedFiles, isRestore: true) {
            // Remove from persistent history after successful restore
            if let bundleFolder = bundleFolderToRemove {
                Task { @MainActor in
                    UndoHistoryManager.shared.removeRecord(bundleFolderPath: bundleFolder)
                }
            }

            finalStatus = true
        } else {
            //            printOS("Trash Error: \(isCLI ? "Failed to run restore CLI commands" : "Failed to run restore privileged commands")")
            updateOnMain {
                AppState.shared.trashError = true
            }
            finalStatus = false
        }

        dispatchSemaphore.signal()
        dispatchSemaphore.wait()
        return finalStatus
    }

    // Helper function to perform shell commands based on available privileges
    private func executeFileCommands(_ commands: String, isCLI: Bool, hasProtectedFiles: Bool, isRestore: Bool = false) -> Bool {
        let semaphore = DispatchSemaphore(value: 0)
        var status = false

        if !hasProtectedFiles {
            return runDirectShellCommand(command: commands).0
        }
        Task {
            if HelperToolManager.shared.isHelperToolInstalled {
                status = await HelperToolManager.shared.runCommand(commands).0
            } else {
                // Authorization Services reports whether the shell launched. Verify that its batch finished too.
                let marker = UUID().uuidString
                let result = performPrivilegedCommands(commands: commands + " && /bin/echo " + marker)
                status = result.0 && result.1.split(separator: "\n").last.map(String.init) == marker
            }
            semaphore.signal()
        }
        semaphore.wait()

        return status
    }

    // Helper to run direct non-privileged shell commands
    private func runDirectShellCommand(command: String) -> (Bool, String) {
        let task = Process()
        task.launchPath = "/bin/sh"
        task.arguments = ["-c", command]

        let pipe = Pipe()
        task.standardOutput = pipe
        task.standardError = pipe

        task.launch()
        task.waitUntilExit()

        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        let output = String(data: data, encoding: .utf8) ?? ""

        if output.lowercased().contains("permission denied") {
            return (false, output)
        }

        return (task.terminationStatus == 0, output)
    }

}

extension URL {
    var isProtected: Bool {
        !FileManager.default.isWritableFile(atPath: self.path)
    }
}
