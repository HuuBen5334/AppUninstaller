import Foundation

enum IdentifierMatch {
    private static let fileSuffixes: Set<String> = ["plist", "savedstate", "binarycookies", "sfl", "sfl2", "sfl3", "sfl4", "log"]

    /// Editions that ship as separate apps next to the main one, such as `com.google.Chrome.canary`.
    private static let releaseChannels: Set<String> = ["alpha", "beta", "canary", "ce", "dev", "nightly", "preview"]

    /// How much of `fileName` the identifier accounts for, or nil when they are unrelated.
    /// `com.a.app` owns `com.a.app` and `com.a.app.helper.plist`, never `com.a.apple`.
    static func length(of identifier: String, in fileName: String) -> Int? {
        let id = identifier.lowercased()
        let name = fileName.lowercased()
        guard id.contains(".") else { return nil }
        if name == id { return id.count }
        guard name.hasPrefix(id + ".") else { return nil }
        let rest = name.dropFirst(id.count + 1)
        guard !releaseChannels.contains(String(rest.prefix { $0 != "." })) else { return nil }
        let isSpecific = id.split(separator: ".").count >= 3
        return isSpecific || fileSuffixes.contains(String(rest)) ? id.count : nil
    }

    /// Group containers are prefixed with `group.` or a ten-character team identifier.
    static func withoutGroupPrefix(_ name: String) -> String {
        guard let dot = name.firstIndex(of: ".") else { return name }
        let prefix = name[..<dot]
        let isTeamID = prefix.count == 10 && prefix.allSatisfy { $0.isASCII && ($0.isUppercase || $0.isNumber) }
        guard isTeamID || prefix.lowercased() == "group" else { return name }
        return withoutGroupPrefix(String(name[name.index(after: dot)...]))
    }
}
