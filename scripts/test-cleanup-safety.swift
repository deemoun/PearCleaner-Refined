// Run with the production policy using swiftc -parse-as-library.
import Foundation

@main
enum CleanupSafetyTests {
    static func main() throws {
        let fileManager = FileManager.default
        let root = fileManager.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try fileManager.createDirectory(at: root, withIntermediateDirectories: false)
        defer { try? fileManager.removeItem(at: root) }
        func url(_ suffix: String) -> URL { root.appendingPathComponent(suffix) }
        for path in ["Documents/OpenSCAD", "Public", "Library/Application Support/Firefox/Profiles",
                     "Library/Application Support/Google", ".cache/huggingface", "Library/Preferences/org.cups.PrintingPrefs.plist",
                     "Library/Application Scripts/group.is.workflow.my", "Library/Containers/com.apple.quicklook.ThumbnailsAgent"] {
            precondition(CleanupSafety.protected(url(path), home: root.path), path)
        }
        let excluded = url("custom/keep")
        let alias = url("alias")
        try fileManager.createDirectory(at: excluded, withIntermediateDirectories: true)
        try fileManager.createSymbolicLink(at: alias, withDestinationURL: excluded)
        for target in [alias, url("custom"), url("custom/keep/child")] {
            precondition(CleanupSafety.protected(target, exclusions: [excluded.path], home: root.path))
        }
        precondition(!CleanupSafety.protected(url("custom/keep-old"), exclusions: [excluded.path], home: root.path))
        func owned(_ path: String, others: Set<String> = []) -> Bool {
            CleanupSafety.matchesOwner(url("Library/" + path), bundleID: "org.fixture.Pixelmator", groupIDs: ["group.fixture"], otherGroups: others)
        }
        precondition(owned("Preferences/org.fixture.Pixelmator.plist"))
        precondition(!owned("Preferences/com.apple.Pixelmator.plist"))
        precondition(!owned("Containers/org.other.Pixelmator/Data/Library/Caches"))
        precondition(owned("Group Containers/group.fixture"))
        precondition(!owned("Group Containers/group.fixture", others: ["group.fixture"]))
        let applications = url("Custom Apps")
        for name in ["Pixelmator", "Short"] {
            let contents = applications.appendingPathComponent(name + ".app/Contents")
            try fileManager.createDirectory(at: contents, withIntermediateDirectories: true)
            let data = try PropertyListSerialization.data(fromPropertyList: [
                "CFBundleIdentifier": "org.fixture." + name, "CFBundleName": name, "CFBundlePackageType": "APPL"
            ], format: .xml, options: 0)
            try data.write(to: contents.appendingPathComponent("Info.plist"))
        }
        let inventory = try CleanupInventory.load(folders: [applications.path], entitlements: { _ in ["group.fixture"] })
        precondition(Set(inventory.map(\.appName)) == ["Short", "Pixelmator"])
        precondition(inventory.allSatisfy { $0.entitlements == ["group.fixture"] })
        // Overlapping configured folders must not duplicate an installed app.
        let aliasFolder = url("Application Alias")
        try fileManager.createSymbolicLink(at: aliasFolder, withDestinationURL: applications)
        let deduplicated = try CleanupInventory.load(folders: [applications.path, aliasFolder.path], entitlements: { _ in nil })
        precondition(deduplicated.count == 2)
        // A malformed sibling must invalidate the entire inventory.
        let broken = applications.appendingPathComponent("Broken.app")
        try fileManager.createDirectory(at: broken, withIntermediateDirectories: false)
        do {
            _ = try CleanupInventory.load(folders: [applications.path], entitlements: { _ in nil })
            fatalError("Malformed apps must stop the scan")
        } catch {
            precondition(error.localizedDescription.contains("Broken.app"))
        }
        try fileManager.removeItem(at: broken)
        let empty = url("Empty")
        try fileManager.createDirectory(at: empty, withIntermediateDirectories: true)
        for paths in [[empty.path], [applications.path, url("Missing").path]] {
            do {
                _ = try CleanupInventory.load(folders: paths, entitlements: { _ in nil })
                fatalError("An incomplete inventory must stop the scan")
            } catch { /* Expected inventory failure. */ }
        }
        print("Passed cleanup path, exclusion, ownership, and inventory tests")
    }
}
