import Foundation

extension InstalledApp {
    /// How much of the item's name one of the app's IDs accounts for, or nil when they are unrelated.
    func identifierLength(of url: URL) -> Int? {
        var name = IdentifierMatch.withoutGroupPrefix(url.lastPathComponent)
        if UUID(uuidString: name) != nil {
            let metadata = readPropertyList(url.appendingPathComponent(".com.apple.containermanagerd.metadata.plist"))
            guard let id = metadata?["MCMMetadataIdentifier"] as? String else { return nil }
            name = id
        }
        let ids = [bundleID].compactMap { $0 } + helperIDs
        return ids.compactMap { IdentifierMatch.length(of: $0, in: name) }.max()
    }

    /// True for `Google/Chrome` when the app is Google Chrome.
    func claimsInVendorFolder(_ url: URL) -> Bool {
        guard let vendor = vendorKey, normalizedName(url.deletingLastPathComponent().lastPathComponent) == vendor else { return false }
        let key = Self.nameKey(url.lastPathComponent)
        return nameKeys.contains(key) || (key.count >= 3 && nameKeys.contains(vendor + key))
    }

    static func nameKey(_ fileName: String) -> String {
        let removable = ["plist", "log", "savedstate", "plugin", "prefpane", "qlgenerator", "workflow", "service"]
        let url = URL(fileURLWithPath: "/" + fileName)
        let base = removable.contains(url.pathExtension.lowercased()) ? url.deletingPathExtension().lastPathComponent : fileName
        return normalizedName(base)
    }
}
