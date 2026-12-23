import Foundation

/// What the cleaner offers. The order is the order on screen: kinds that need a decision come first.
public enum CleanupKind: CaseIterable, Sendable {
    case oldDownload
    case unknownCache
    case appCache
    case developerCache
    case temporary
    case partialDownload
    case log

    public var title: String {
        switch self {
        case .oldDownload: "Old downloads"
        case .unknownCache: "Unrecognized caches"
        case .appCache: "App caches"
        case .developerCache: "Developer caches"
        case .temporary: "Temporary files"
        case .partialDownload: "Unfinished downloads"
        case .log: "Logs and crash reports"
        }
    }

    public var explanation: String {
        switch self {
        case .oldDownload: "Not opened, changed or added for 6 months"
        case .unknownCache: "No exact match with an installed app"
        case .appCache: "The app can rebuild it"
        case .developerCache: "The tool can download or build it again"
        case .temporary: "Unchanged for 7 days"
        case .partialDownload: "A partial download, unchanged for 7 days"
        case .log: "Unchanged for 30 days"
        }
    }

    /// Kinds that start unticked, because only the person can tell whether the files matter.
    public var needsDecision: Bool { self == .oldDownload || self == .unknownCache }

    /// Caches of any app, as opposed to those of tools known to keep nothing else there.
    var mayHoldWork: Bool { self == .appCache || self == .unknownCache }

    /// How long everything in an item must have been left alone, or nil when age does not matter.
    var minimumAge: TimeInterval? {
        let day: TimeInterval = 24 * 60 * 60
        return switch self {
        case .oldDownload: 183 * day
        case .temporary, .partialDownload: 7 * day
        case .log: 30 * day
        case .developerCache: 10 * 60
        case .unknownCache, .appCache: nil
        }
    }
}

/// The only folders the cleaner reads or removes from.
public struct CleanupFolders: Sendable {
    struct DeveloperCache: Sendable {
        let tool: String
        let url: URL
        /// The app that must be closed before the cache can go, wherever it runs from.
        var app: FileOwner?
    }

    let home: URL
    let caches: URL
    let toolCaches: URL
    let temporary: URL?
    let logs: URL
    let crashReports: URL
    let downloads: URL
    let developerCaches: [DeveloperCache]

    init(home: URL, temporary: URL?) {
        self.home = home
        self.temporary = temporary
        caches = home.appendingPathComponent("Library/Caches")
        toolCaches = home.appendingPathComponent(".cache")
        logs = home.appendingPathComponent("Library/Logs")
        crashReports = logs.appendingPathComponent("DiagnosticReports")
        downloads = home.appendingPathComponent("Downloads")
        developerCaches = [
            DeveloperCache(tool: "Xcode", url: home.appendingPathComponent("Library/Developer/Xcode/DerivedData"),
                           app: FileOwner(name: "Xcode", bundleID: "com.apple.dt.Xcode")),
            DeveloperCache(tool: "Homebrew", url: caches.appendingPathComponent("Homebrew")),
            DeveloperCache(tool: "pip", url: caches.appendingPathComponent("pip")),
            DeveloperCache(tool: "uv", url: toolCaches.appendingPathComponent("uv")),
            DeveloperCache(tool: "npm", url: home.appendingPathComponent(".npm/_cacache")),
        ]
    }

    /// Endings browsers give a download until it is complete.
    static let partialDownloadEndings: Set<String> = ["crdownload", "download", "opdownload", "part"]
}
