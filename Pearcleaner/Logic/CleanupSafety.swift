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
