import Foundation

/// Where apps live and where they leave files. Tests point this at a temporary folder.
public struct FileSystemLayout: Sendable {
    public let applicationFolders: [URL]
    /// Never listed for removal, but their files are not up for grabs either.
    let systemApplicationFolders: [URL]
    public let locations: [SearchLocation]
    public let userLaunchAgents: URL
    public let cleanup: CleanupFolders

    /// macOS gives each account a cache folder and a temporary folder of its own, outside the home folder.
    public init(root: URL, home: URL, accountCaches: URL? = nil, accountTemporary: URL? = nil) {
        applicationFolders = [root.appendingPathComponent("Applications"), home.appendingPathComponent("Applications")]
        systemApplicationFolders = ["System/Applications", "System/Library/CoreServices"].map(root.appendingPathComponent)
        let user = home.appendingPathComponent("Library")
        let system = root.appendingPathComponent("Library")
        userLaunchAgents = user.appendingPathComponent("LaunchAgents")
        cleanup = CleanupFolders(home: home, temporary: accountTemporary)

        func make(_ base: URL, _ path: String, _ category: Category, _ matching: SearchLocation.Matching) -> SearchLocation {
            SearchLocation(url: path.isEmpty ? base : base.appendingPathComponent(path), category: category, matching: matching)
        }
        let folders: SearchLocation.Matching = [.identifier, .name, .vendorFolder]
        let recents = "Application Support/com.apple.sharedfilelist/com.apple.LSSharedFileList.ApplicationRecentDocuments"

        locations = [
            make(user, "Application Support", .data, folders),
            make(user, "Containers", .data, .identifier),
            make(user, "Group Containers", .data, .identifier),
            make(user, "Application Scripts", .data, .identifier),
            make(user, "WebKit", .data, .identifier),
            make(user, "HTTPStorages", .data, .identifier),
            make(user, "Cookies", .data, .identifier),
            make(user, "Saved Application State", .data, .identifier),
            make(user, "Autosave Information", .data, .identifier),
            make(user, recents, .data, .identifier),
            make(user, "Preferences", .settings, folders),
            make(user, "Preferences/ByHost", .settings, .identifier),
            make(user, "Caches", .caches, folders),
            make(user, "Logs", .logs, folders),
            make(user, "Logs/DiagnosticReports", .logs, .crashReport),
            make(user, "Application Support/CrashReporter", .logs, .crashReport),
            make(user, "LaunchAgents", .background, .launchItem),
            make(user, "Internet Plug-Ins", .plugIns, [.identifier, .name]),
            make(user, "PreferencePanes", .plugIns, [.identifier, .name]),
            make(user, "QuickLook", .plugIns, [.identifier, .name]),
            make(user, "Services", .plugIns, [.identifier, .name]),
            make(user, "", .data, [.name, .vendorFolder]),
            make(home, "", .settings, .hiddenName),
            make(home, ".config", .settings, .name),
            make(home, ".cache", .caches, .name),
            make(home, ".local/share", .data, .name),
            make(system, "Application Support", .data, folders),
            make(system, "Preferences", .settings, folders),
            make(system, "Caches", .caches, folders),
            make(system, "Logs", .logs, folders),
            make(system, "Logs/DiagnosticReports", .logs, .crashReport),
            make(system, "LaunchAgents", .background, .launchItem),
            make(system, "LaunchDaemons", .background, .launchItem),
            make(system, "PrivilegedHelperTools", .background, .identifier),
            make(system, "Internet Plug-Ins", .plugIns, [.identifier, .name]),
            make(system, "PreferencePanes", .plugIns, [.identifier, .name]),
            make(system, "QuickLook", .plugIns, [.identifier, .name]),
        ] + [accountCaches, accountTemporary].compactMap { $0 }.map { SearchLocation(url: $0, category: .caches, matching: .identifier) }
    }

    #if os(macOS)
    public static func current() -> FileSystemLayout {
        func accountFolder(_ name: Int32) -> URL? {
            var buffer = [UInt8](repeating: 0, count: 1024)
            let length = buffer.withUnsafeMutableBytes {
                confstr(name, $0.baseAddress?.assumingMemoryBound(to: CChar.self), $0.count)
            }
            guard length > 1, length <= buffer.count else { return nil }
            return URL(fileURLWithPath: String(decoding: buffer[..<(length - 1)], as: UTF8.self), isDirectory: true)
        }
        return FileSystemLayout(
            root: URL(fileURLWithPath: "/"),
            home: FileManager.default.homeDirectoryForCurrentUser,
            accountCaches: accountFolder(_CS_DARWIN_USER_CACHE_DIR),
            accountTemporary: accountFolder(_CS_DARWIN_USER_TEMP_DIR)
        )
    }
    #endif
}

public enum Category: String, CaseIterable, Sendable {
    case application = "Application"
    case data = "App data"
    case settings = "Settings"
    case caches = "Caches"
    case logs = "Logs"
    case background = "Background items"
    case plugIns = "Plug-ins"
}

public struct SearchLocation: Sendable {
    struct Matching: OptionSet, Sendable {
        let rawValue: Int
        static let identifier = Matching(rawValue: 1 << 0)
        static let name = Matching(rawValue: 1 << 1)
        /// Look one level into a folder named after the vendor, such as Google/Chrome.
        static let vendorFolder = Matching(rawValue: 1 << 2)
        static let launchItem = Matching(rawValue: 1 << 3)
        static let crashReport = Matching(rawValue: 1 << 4)
        /// Dot-folders only, such as ~/.vscode.
        static let hiddenName = Matching(rawValue: 1 << 5)
    }

    public let url: URL
    public let category: Category
    let matching: Matching
}
