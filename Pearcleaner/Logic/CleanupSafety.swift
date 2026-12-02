import Foundation

enum CleanupSafety {
    static func overlaps(_ a: String, _ b: String) -> Bool {
        let x = URL(fileURLWithPath: a).standardizedFileURL.pathComponents.map { $0.lowercased() }
        let y = URL(fileURLWithPath: b).standardizedFileURL.pathComponents.map { $0.lowercased() }
        return x.starts(with: y) || y.starts(with: x)
    }

    static func protected(_ url: URL, exclusions: [String] = [], home: String = NSHomeDirectory()) -> Bool {
        let roots = [".ollama", ".cache/huggingface", ".cache/lm-studio", ".lmstudio/models",
                     "Library/Caches/ollama", "Library/Application Support/Google/Chrome",
                     "Library/Application Support/Firefox", "Library/Group Containers/group.is.workflow",
                     "Library/Group Containers/group.is.workflow.my.app",
                     "Library/Application Scripts/group.is.workflow.my", "Library/Application Scripts/group.is.workflow.shortcuts",
                     "Library/Preferences/org.cups.PrintingPrefs", "Library/Preferences/PrintingPrefs", "Library/Preferences/org.cups.PrintingPrefs.plist",
                     "Library/Containers/com.apple.quicklook.ThumbnailsAgent",
                     "Documents", "Public"].map { home + "/" + $0 }
        let paths = [url.standardizedFileURL.path, url.resolvingSymlinksInPath().standardizedFileURL.path]
        return paths.contains { path in
            let recentRoot = URL(fileURLWithPath: home).appendingPathComponent(AppDataOwnership.recentRelativePath)
            if recentRoot.pathComponents.map({ $0.lowercased() }).starts(with: URL(fileURLWithPath: path).pathComponents.map({ $0.lowercased() })) { return true }
            let parts = URL(fileURLWithPath: path).pathComponents.map { $0.lowercased() }
            if parts.contains("library"), let caches = parts.firstIndex(of: "caches"),
               caches + 1 < parts.count, parts[caches + 1].hasPrefix("com.apple.") { return true }
            if parts.contains("org.cups.printingprefs") || parts.contains("org.cups.printingprefs.plist") { return true }
            if parts.contains(where: { $0 == "printingprefs" || $0 == "printingprefs.plist" || $0.hasPrefix("group.is.workflow.") || $0.hasPrefix("com.apple.quicklook.") }) { return true }
            return (roots + exclusions.filter { $0.hasPrefix("/") }).contains { overlaps(path, $0) }
        }
    }

    static func matchesOwner(_ url: URL, bundleID: String, groupIDs: [String], otherGroups: Set<String>) -> Bool {
        let parts = url.standardizedFileURL.pathComponents
        guard let library = parts.firstIndex(where: { $0.caseInsensitiveCompare("Library") == .orderedSame }), library + 1 < parts.count else { return true }
        let tail = Array(parts.dropFirst(library + 1))
        guard let kind = tail.first, ["preferences", "containers", "group containers"].contains(kind.lowercased()) else { return true }
        guard tail.count >= 2, !bundleID.isEmpty else { return false }
        let owner = tail[1]
        switch kind.lowercased() {
        case "preferences": return tail.count == 2 && owner == bundleID + ".plist"
        case "containers": return owner == bundleID
        default: return groupIDs.contains(owner) && !otherGroups.contains(owner)
        }
    }
}

struct CleanupInventory {
    let path: URL
    let bundleIdentifier: String
    let appName: String
    let entitlements: [String]

    // Cleanup needs identities, not application icons or Spotlight metadata.
    static func load(folders: [String], entitlements: (String) -> [String]?) throws -> [Self] {
        var pending = folders.map { URL(fileURLWithPath: $0) }
        var visited = Set<String>()
        var apps: [Self] = []
        while let candidate = pending.popLast() {
            let directory = candidate.resolvingSymlinksInPath().standardizedFileURL
            guard visited.insert(directory.path).inserted else { continue }
            let keys: [URLResourceKey] = [.isDirectoryKey, .isSymbolicLinkKey]
            let children = try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: keys)
            for child in children {
                if child.pathExtension.lowercased() == "app" {
                    var bundle = Bundle(url: child)
                    if bundle?.bundleIdentifier == nil {
                        let wrapper = child.appendingPathComponent("Wrapper")
                        if FileManager.default.fileExists(atPath: wrapper.path) {
                            bundle = try FileManager.default.contentsOfDirectory(at: wrapper, includingPropertiesForKeys: nil)
                                .filter { $0.pathExtension == "app" }.compactMap { Bundle(url: $0) }.first
                        }
                    }
                    guard let bundle, let id = bundle.bundleIdentifier, !id.isEmpty else {
                        throw NSError(domain: "Refined", code: 1, userInfo: [NSLocalizedDescriptionKey: "Cannot identify installed app: " + child.path])
                    }
                    apps.append(Self(path: child, bundleIdentifier: id, appName: child.deletingPathExtension().lastPathComponent,
                                     entitlements: entitlements(bundle.bundleURL.path) ?? []))
                } else {
                    let values = try child.resourceValues(forKeys: Set(keys))
                    if values.isDirectory == true && values.isSymbolicLink != true { pending.append(child) }
                }
            }
        }
        guard !apps.isEmpty else {
            throw NSError(domain: "Refined", code: 2, userInfo: [NSLocalizedDescriptionKey: "No installed apps found. Check application folders: " + folders.joined(separator: ", ")])
        }
        return apps
    }
}

// Exact per-app data that cannot be attributed safely by a filename fragment.
struct AppDataOwnership {
    let home: URL
    let bundleID: String
    private(set) var verified = Set<String>()

    var containers: URL { home.appendingPathComponent("Library/Containers") }
    var sharedLists: URL { home.appendingPathComponent("Library/Application Support/com.apple.sharedfilelist") }
    static let recentRelativePath = "Library/Application Support/com.apple.sharedfilelist/com.apple.LSSharedFileList.ApplicationRecentDocuments"
    var recent: URL { home.appendingPathComponent(Self.recentRelativePath) }

    init(app: URL, bundleID: String, inventory: [CleanupInventory]?, home: URL = FileManager.default.homeDirectoryForCurrentUser) {
        self.home = home.resolvingSymlinksInPath()
        self.bundleID = bundleID
        guard Self.isType(app, .typeDirectory, beneath: app.deletingLastPathComponent()),
              Self.validID(bundleID), let inventory,
              let target = inventory.first(where: { $0.path.resolvingSymlinksInPath().path == app.resolvingSymlinksInPath().path }),
              target.bundleIdentifier == bundleID else { return }
        do {
            var claimed = Set<String>()
            let extensions = try Self.extensions(in: target.path)
            for other in inventory where other.path.resolvingSymlinksInPath().path != target.path.resolvingSymlinksInPath().path {
                guard other.bundleIdentifier.caseInsensitiveCompare(bundleID) != .orderedSame else { return }
                claimed.insert(other.bundleIdentifier.lowercased())
                claimed.formUnion(try Self.extensions(in: other.path.resolvingSymlinksInPath()).map { $0.lowercased() })
            }
            for id in extensions where !claimed.contains(id.lowercased()) {
                let url = containers.appendingPathComponent(id)
                if Self.isType(url, .typeDirectory, beneath: self.home) { verified.insert(url.path) }
            }
            let url = recent.appendingPathComponent(bundleID + ".sfl4")
            if !claimed.contains(bundleID.lowercased()), Self.isType(url, .typeRegular, beneath: self.home) { verified.insert(url.path) }
        } catch {
            // An unreadable plug-in bundle leaves its ownership unknown.
        }
    }

    // Self-removal uses an allowlist independent of scanner matches and UI selection.
    func selfUninstallItems(app: URL, inventory: [CleanupInventory]?) -> [URL] {
        guard bundleID == "com.deemoun.PearCleanerRefined",
              app.pathExtension == "app", Bundle(url: app)?.bundleIdentifier == bundleID,
              Self.isType(app, .typeDirectory) else { return [] }
        var items = [app]
        guard let owners = inventory?.filter({ $0.bundleIdentifier.caseInsensitiveCompare(bundleID) == .orderedSame }),
              owners.count == 1, owners[0].path.standardizedFileURL.path == app.standardizedFileURL.path else { return items }
        let preferences = home.appendingPathComponent("Library/Preferences").appendingPathComponent(bundleID + ".plist")
        if Self.isType(preferences, .typeRegular, beneath: home) { items.append(preferences) }
        let list = recent.appendingPathComponent(bundleID + ".sfl4")
        if verified.contains(list.path) { items.append(list) }
        return items
    }

    private static func validID(_ id: String) -> Bool {
        id.range(of: #"^[A-Za-z0-9-]+(?:\.[A-Za-z0-9-]+)+$"#, options: .regularExpression) != nil
    }

    private static func isType(_ url: URL, _ type: FileAttributeType, beneath root: URL? = nil) -> Bool {
        var component = url
        while component.path != "/" && component.path != root?.path {
            var metadata = stat()
            guard lstat(component.path, &metadata) == 0, metadata.st_mode & S_IFMT != S_IFLNK else { return false }
            component.deleteLastPathComponent()
        }
        return (try? FileManager.default.attributesOfItem(atPath: url.path)[.type] as? FileAttributeType) == type
    }

    private static func extensions(in app: URL) throws -> Set<String> {
        let dir = app.appendingPathComponent("Contents/PlugIns")
        var info = stat()
        if lstat(dir.path, &info) != 0 {
            if errno == ENOENT { return [] }
            throw CocoaError(.fileReadNoPermission)
        }
        guard isType(dir, .typeDirectory, beneath: app) else { throw CocoaError(.fileReadUnknown) }
        var ids = Set<String>()
        for ext in try FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)
            where ext.pathExtension.lowercased() == "appex" {
            let plist = ext.appendingPathComponent("Contents/Info.plist")
            guard isType(plist, .typeRegular, beneath: app),
                  let metadata = try PropertyListSerialization.propertyList(from: Data(contentsOf: plist), format: nil) as? [String: Any],
                  let id = metadata["CFBundleIdentifier"] as? String, validID(id) else { throw CocoaError(.fileReadCorruptFile) }
            ids.insert(id)
        }
        return ids
    }

    // nil delegates ordinary items to the existing uninstall ownership rules.
    func decision(for url: URL) -> Bool? {
        for candidate in [url.standardizedFileURL, url.resolvingSymlinksInPath().standardizedFileURL] {
            let path = candidate.path
            if CleanupSafety.overlaps(path, sharedLists.path) ||
                (CleanupSafety.overlaps(path, containers.path) && !path.hasPrefix(containers.path + "/" + bundleID + "/") &&
                 path != containers.appendingPathComponent(bundleID).path) {
                return verified.contains(url.path) && Self.isType(url, path.hasPrefix(recent.path + "/") ? .typeRegular : .typeDirectory, beneath: home)
            }
        }
        return nil
    }
}

extension CleanupSafety {
    static func migrateFolderPreferences(_ defaults: UserDefaults, previousDomain: String, keys: [String]) {
        let migrationKey = "settings.folders.migratedRefinedDomain"
        if !defaults.bool(forKey: migrationKey),
           let previous = defaults.persistentDomain(forName: previousDomain) {
            for key in keys where defaults.object(forKey: key) == nil {
                if let paths = previous[key] as? [String] { defaults.set(paths, forKey: key) }
            }
            defaults.set(true, forKey: migrationKey)
        }
    }
}
