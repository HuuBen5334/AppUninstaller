import Foundation

/// An application bundle found on disk, with every identity it can leave files under.
public struct InstalledApp: Identifiable, Hashable, Sendable {
    public let url: URL
    public let name: String
    public let version: String?
    public let bundleID: String?
    /// Identifiers of helpers shipped inside the bundle or declared as privileged tools.
    public let helperIDs: Set<String>
    /// App groups from the code signature's entitlements.
    public let appGroups: Set<String>
    /// Normalised names the app may use for its folders.
    let nameKeys: Set<String>
    let executableName: String?

    public var id: String { url.path }
    public var isFromApple: Bool { Self.isAppleID(bundleID) }

    var vendorKey: String? {
        guard let parts = bundleID?.split(separator: "."), parts.count >= 3 else { return nil }
        let key = normalizedName(String(parts[1]))
        return key.count >= 3 ? key : nil
    }
}

func normalizedName(_ text: String) -> String {
    String(text.lowercased().unicodeScalars.filter(CharacterSet.alphanumerics.contains).map(Character.init))
}

extension InstalledApp {
    private static let genericNames: Set<String> = [
        "app", "application", "client", "desktop", "electron", "helper", "launcher", "mac", "macos", "main", "osx",
    ]

    /// Reads a bundle. Returns nil when it has no readable Info.plist.
    init?(bundle url: URL, signature: (URL) -> CodeSignature) {
        guard let info = Self.infoPlist(of: url) else { return nil }
        func string(_ key: String) -> String? {
            (info[key] as? String).flatMap { $0.isEmpty ? nil : $0 }
        }
        let fileName = url.deletingPathExtension().lastPathComponent
        let bundleID = string("CFBundleIdentifier")
        let idParts = bundleID?.split(separator: ".").map(String.init) ?? []

        var names = [fileName, string("CFBundleName"), string("CFBundleDisplayName")].compactMap { $0 }
        if idParts.count >= 3, let last = idParts.last, last.count >= 4 { names.append(last) }

        self.url = url
        self.name = fileName
        self.version = string("CFBundleShortVersionString")
        self.bundleID = bundleID
        self.executableName = string("CFBundleExecutable")
        self.nameKeys = Set(names.map(normalizedName)).filter { $0.count >= 3 && !Self.genericNames.contains($0) }

        let privileged = (info["SMPrivilegedExecutables"] as? [String: Any]).map { Set($0.keys) } ?? []
        let isApple = Self.isAppleID(bundleID)
        self.helperIDs = privileged.filter { isApple || !Self.isAppleID($0) }.union(Self.embeddedIDs(in: url, vendorOf: idParts))
        self.appGroups = isApple ? [] : signature(url).appGroups
    }

    private static func isAppleID(_ id: String?) -> Bool {
        id?.lowercased().hasPrefix("com.apple.") ?? false
    }

    private static func infoPlist(of bundle: URL) -> [String: Any]? {
        let standard = bundle.appendingPathComponent("Contents/Info.plist")
        if let info = readPropertyList(standard) { return info }
        let wrapper = bundle.appendingPathComponent("Wrapper")
        let inner = directoryEntries(wrapper).first { $0.pathExtension == "app" }
        return inner.flatMap { readPropertyList($0.appendingPathComponent("Info.plist")) }
    }

    /// Only helpers from the app's own vendor count, so bundled third-party updaters are never claimed.
    private static func embeddedIDs(in bundle: URL, vendorOf idParts: [String]) -> Set<String> {
        guard idParts.count >= 3 else { return [] }
        let vendor = (idParts.prefix(2).joined(separator: ".") + ".").lowercased()
        let folders = ["PlugIns", "Extensions", "XPCServices", "Helpers", "Library/LoginItems", "Library/SystemExtensions"]
        var ids: Set<String> = []
        for folder in folders {
            for item in directoryEntries(bundle.appendingPathComponent("Contents/\(folder)")) {
                let info = readPropertyList(item.appendingPathComponent("Contents/Info.plist"))
                if let id = info?["CFBundleIdentifier"] as? String, id.lowercased().hasPrefix(vendor) { ids.insert(id) }
            }
        }
        return ids
    }
}

func readPropertyList(_ url: URL) -> [String: Any]? {
    guard let data = try? Data(contentsOf: url) else { return nil }
    return (try? PropertyListSerialization.propertyList(from: data, format: nil)) as? [String: Any]
}

func directoryEntries(_ url: URL) -> [URL] {
    ((try? FileManager.default.contentsOfDirectory(atPath: url.path)) ?? []).sorted().map(url.appendingPathComponent)
}
