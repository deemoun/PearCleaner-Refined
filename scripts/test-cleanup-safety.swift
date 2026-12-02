// Run with the production policy using swiftc -parse-as-library.
import Foundation

@main
enum CleanupSafetyTests {
    static func main() throws {
        let oldDomain = "test.refined.old." + UUID().uuidString
        let newDomain = "test.refined.new." + UUID().uuidString
        let defaults = UserDefaults(suiteName: newDomain)!
        defer {
            defaults.removePersistentDomain(forName: oldDomain)
            defaults.removePersistentDomain(forName: newDomain)
        }
        defaults.setPersistentDomain(["apps": ["/custom"], "excluded": ["/keep"]], forName: oldDomain)
        defaults.set(["/new"], forKey: "apps")
        CleanupSafety.migrateFolderPreferences(defaults, previousDomain: oldDomain, keys: ["apps", "excluded"])
        precondition(defaults.stringArray(forKey: "apps") == ["/new"])
        precondition(defaults.stringArray(forKey: "excluded") == ["/keep"])
        defaults.removeObject(forKey: "excluded")
        CleanupSafety.migrateFolderPreferences(defaults, previousDomain: oldDomain, keys: ["apps", "excluded"])
        precondition(defaults.object(forKey: "excluded") == nil)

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
        let fixtureHome = root.resolvingSymlinksInPath()
        let refinedID = "com.deemoun.PearCleanerRefined"
        // macOS exposes the temporary directory through the /var symlink.
        let physicalRoot = fixtureHome.path.hasPrefix("/var/") ? URL(fileURLWithPath: "/private" + fixtureHome.path) : fixtureHome
        let running = physicalRoot.appendingPathComponent("Refined Test.app")
        let contents = running.appendingPathComponent("Contents")
        try fileManager.createDirectory(at: contents, withIntermediateDirectories: true)
        try PropertyListSerialization.data(fromPropertyList: ["CFBundleIdentifier": refinedID, "CFBundlePackageType": "APPL"],
                                           format: .xml, options: 0).write(to: contents.appendingPathComponent("Info.plist"))
        let preference = fixtureHome.appendingPathComponent("Library/Preferences/" + refinedID + ".plist")
        let metal = fixtureHome.appendingPathComponent("Library/Caches/com.apple.metal")
        try fileManager.createDirectory(at: metal, withIntermediateDirectories: true)
        try fileManager.createDirectory(at: preference.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data().write(to: preference)
        let selfRecord = CleanupInventory(path: running, bundleIdentifier: refinedID, appName: "Refined", entitlements: [])
        func selfItems(_ records: [CleanupInventory]?) -> Set<String> {
            let policy = AppDataOwnership(app: running, bundleID: refinedID, inventory: records, home: fixtureHome)
            return Set(policy.selfUninstallItems(app: running, inventory: records).map(\.path))
        }
        precondition(selfItems([selfRecord]) == [running.path, preference.path])
        precondition(selfItems(nil) == [running.path])
        precondition(selfItems([selfRecord, selfRecord]) == [running.path])
        try fileManager.removeItem(at: preference)
        try fileManager.createSymbolicLink(at: preference, withDestinationURL: metal)
        precondition(selfItems([selfRecord]) == [running.path])
        let id = "org.fixture.Pixelmator"
        let pluginID = id + ".preview"
        let target = inventory.first { $0.bundleIdentifier == id }!
        let other = inventory.first { $0.bundleIdentifier != id }!
        func addExtension(to bundle: URL, id: String) throws {
            let contents = bundle.appendingPathComponent("Contents/PlugIns/Preview.appex/Contents")
            try fileManager.createDirectory(at: contents, withIntermediateDirectories: true)
            let data = try PropertyListSerialization.data(fromPropertyList: ["CFBundleIdentifier": id], format: .xml, options: 0)
            try data.write(to: contents.appendingPathComponent("Info.plist"))
        }
        try addExtension(to: target.path, id: pluginID)
        let container = fixtureHome.appendingPathComponent("Library/Containers/" + pluginID)
        let recent = fixtureHome.appendingPathComponent(AppDataOwnership.recentRelativePath)
        let list = recent.appendingPathComponent(id + ".sfl4")
        try fileManager.createDirectory(at: container, withIntermediateDirectories: true)
        try fileManager.createDirectory(at: recent, withIntermediateDirectories: true)
        try Data("Recent documents fixture".utf8).write(to: list)
        func policy(_ apps: [CleanupInventory]?) -> AppDataOwnership {
            AppDataOwnership(app: target.path, bundleID: id, inventory: apps, home: fixtureHome)
        }
        let unique = policy(inventory)
        precondition(unique.verified == [container.path, list.path])
        precondition(unique.decision(for: container) == true && unique.decision(for: list) == true)
        precondition(unique.decision(for: recent.appendingPathComponent(id + ".sfl4.bak")) == false)
        precondition(unique.decision(for: container.appendingPathComponent("child")) == false)
        precondition(CleanupSafety.protected(recent.deletingLastPathComponent(), home: fixtureHome.path))
        precondition(CleanupSafety.protected(list, exclusions: [recent.path], home: fixtureHome.path))
        precondition(policy(nil).verified.isEmpty)
        let duplicate = CleanupInventory(path: other.path, bundleIdentifier: id, appName: "Copy", entitlements: [])
        precondition(policy([target, duplicate]).verified.isEmpty)
        try addExtension(to: other.path, id: pluginID)
        precondition(policy(inventory).verified == [list.path])
        try fileManager.removeItem(at: list)
        try fileManager.createSymbolicLink(at: list, withDestinationURL: root)
        precondition(unique.decision(for: list) == false && policy(inventory).verified.isEmpty)
        try fileManager.removeItem(at: container)
        try fileManager.createSymbolicLink(at: container, withDestinationURL: root)
        precondition(policy([target]).verified.isEmpty)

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
