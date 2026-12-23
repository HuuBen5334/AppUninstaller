import Foundation

/// A path that passed `RemovalPolicy`. Nothing else can be handed to a `Trash`.
public struct RemovableItem: Hashable, Sendable {
    public let url: URL

    fileprivate init(url: URL) {
        self.url = url
    }
}

public struct RemovalPolicy: Sendable {
    let layout: FileSystemLayout

    public init(layout: FileSystemLayout) {
        self.layout = layout
    }

    public func application(_ app: InstalledApp) -> RemovableItem? {
        let path = app.url.path
        guard app.url.pathExtension == "app",
              isPlain(path),
              layout.applicationFolders.contains(where: { isInside(path, $0.path) }),
              !isSystemProtected(path)
        else { return nil }
        return RemovableItem(url: app.url)
    }

    func leftover(_ url: URL, of app: InstalledApp) -> RemovableItem? {
        let path = url.path
        let name = url.lastPathComponent.lowercased()
        guard isPlain(path), !isSystemProtected(path), !Self.protectedNames.contains(name) else { return nil }

        let parent = url.deletingLastPathComponent()
        let isListed = layout.locations.contains { location in
            location.url.path == parent.path
                || (location.matching.contains(.vendorFolder) && location.url.path == parent.deletingLastPathComponent().path)
        }
        guard isListed, !Self.protectedNames.contains(parent.lastPathComponent.lowercased()) || isLocation(parent) else { return nil }

        let holdsSharedFolder = (layout.locations.map(\.url) + layout.applicationFolders).contains {
            $0.path == path || isInside($0.path, path)
        }
        guard !holdsSharedFolder else { return nil }

        if name.contains("com.apple.") {
            guard app.isFromApple, let id = app.bundleID, IdentifierMatch.length(of: id, in: name) != nil else { return nil }
        }
        return RemovableItem(url: url)
    }

    /// Approves an item for the cleaner, together with its size and age. Judges the disk as it is now, so call it again before removal.
    func cleanup(_ url: URL, as kind: CleanupKind, clock: FileClock) -> (item: RemovableItem, reading: FileClock.Reading)? {
        guard isPlain(url.path), !isSystemProtected(url.path), isOwnFileOrFolder(url),
              isRealFolder(url.deletingLastPathComponent()), allows(url, as: kind),
              let reading = clock.read(url, as: kind)
        else { return nil }
        return (RemovableItem(url: url), reading)
    }

    private func allows(_ url: URL, as kind: CleanupKind) -> Bool {
        let folders = layout.cleanup
        let parent = url.deletingLastPathComponent()
        let isDeveloperCache = folders.developerCaches.contains { $0.url.path == url.path }
        guard kind != .developerCache else { return isDeveloperCache }
        guard !url.lastPathComponent.hasPrefix(".") else { return false }

        func isInside(_ folder: URL?) -> Bool { folder?.path == parent.path }
        func isOneFolderInside(_ folder: URL) -> Bool {
            folder.path == parent.deletingLastPathComponent().path && !belongsToMacOS(parent) && !parent.lastPathComponent.hasPrefix(".")
        }
        let holdsModels = Self.modelFolders.contains(url.lastPathComponent.lowercased())
        let isPartial = CleanupFolders.partialDownloadEndings.contains(url.pathExtension.lowercased())
        switch kind {
        case .oldDownload: return isInside(folders.downloads) && !isPartial
        case .partialDownload: return isInside(folders.downloads) && isPartial
        case .developerCache: return isDeveloperCache
        case .appCache: return !isDeveloperCache && !belongsToMacOS(url) && !holdsModels && (isInside(folders.caches) || isOneFolderInside(folders.caches))
        case .unknownCache:
            return !isDeveloperCache && !belongsToMacOS(url) && !holdsModels
                && (isInside(folders.caches) || isOneFolderInside(folders.caches) || isInside(folders.toolCaches))
        case .temporary: return isInside(folders.temporary) && !belongsToMacOS(url)
        case .log:
            return !belongsToMacOS(url) && (isInside(folders.logs) || isInside(folders.crashReports) || isOneFolderInside(folders.logs))
        }
    }

    private func belongsToMacOS(_ url: URL) -> Bool {
        let name = url.lastPathComponent.lowercased()
        return name.contains("com.apple.") || Self.protectedNames.contains(name) || Self.unprefixedAppleNames.contains(name)
    }

    /// True for a folder reached from the home or temporary folder without passing through a link.
    func isRealFolder(_ url: URL) -> Bool {
        guard isPlain(url.path) else { return false }
        let folders = layout.cleanup
        var folder = url
        while fileKind(folder) == .directory {
            if folder.path == folders.home.path || folder.path == folders.temporary?.path { return true }
            guard folder.path != "/" else { return false }
            folder = folder.deletingLastPathComponent()
        }
        return false
    }

    /// Items of other accounts would need a password.
    private func isOwnFileOrFolder(_ url: URL) -> Bool {
        var status = stat()
        guard lstat(url.path, &status) == 0, status.st_uid == getuid() else { return false }
        return [.file, .directory].contains(FileKind(status))
    }

    private func isLocation(_ url: URL) -> Bool {
        layout.locations.contains { $0.url.path == url.path }
    }

    private func isPlain(_ path: String) -> Bool {
        path.hasPrefix("/") && !path.split(separator: "/").contains { $0 == ".." || $0 == "." }
    }

    private func isInside(_ path: String, _ folder: String) -> Bool {
        path.hasPrefix(folder.hasSuffix("/") ? folder : folder + "/")
    }

    private func isSystemProtected(_ path: String) -> Bool {
        if path == "/System" || path.hasPrefix("/System/") { return true }
        #if canImport(Darwin)
        var status = stat()
        return lstat(path, &status) == 0 && status.st_flags & UInt32(SF_RESTRICTED) != 0
        #else
        return false
        #endif
    }

    /// Folders macOS or the user's own tools rely on, whatever an app happens to be called.
    static let protectedNames: Set<String> = Set([
        "Accessibility", "Accounts", "AddressBook", "Animoji", "App Store", "Apple", "AppleMediaServices",
        "Application Scripts", "Application Support", "Assistant", "Assistants", "Audio", "Autosave Information", "Biome", "Caches",
        "Calendars", "CallHistoryDB", "CallHistoryTransactions", "CloudDocs", "CloudStorage", "ColorPickers",
        "Compositions", "Contacts", "ContainerManager", "Containers", "Cookies", "CoreData", "CoreFollowUp", "CrashReporter",
        "Daemon Containers", "DataDeliveryServices", "Developer", "DifferentialPrivacy", "DiskImages", "Dock",
        "DoNotDisturb", "DuetExpertCenter", "Extensions", "FaceTime", "Favorites", "FileProvider", "Finance", "FinanceBackup",
        "FontCollections", "Fonts", "Frameworks", "FrontBoard", "GameKit", "Group Containers", "HomeKit",
        "HTTPStorages", "iCloud", "icdd", "IdentityServices", "Input Methods", "IntelligencePlatform", "Intents",
        "Internet Plug-Ins", "iTunes", "Keyboard Layouts", "KeyboardServices", "Keychains", "Knowledge", "LanguageModeling",
        "LaunchAgents", "LaunchDaemons", "LockdownMode", "Logs", "Mail", "MediaAnalysis", "Messages", "Metadata", "Mobile Documents",
        "MobileSync", "News", "Passes", "PersonalizationPortrait", "Photos", "PreferencePanes", "Preferences",
        "Printers", "PrivilegedHelperTools", "QuickLook", "Reminders", "ResponseKit", "Safari", "SafariSafeBrowsing",
        "Saved Application State", "Screen Savers", "Scripts", "Services", "Sharing", "Shortcuts", "Sounds", "Spotlight",
        "StatusKit", "Suggestions", "SyncedPreferences", "SyncServices", "Translation", "Trial",
        "UnifiedAssetFramework", "Weather", "WebKit",
        ".aws", ".azure", ".bash_history", ".bash_profile", ".bashrc", ".cache", ".config", ".git", ".gitconfig", ".gnupg",
        ".kube", ".local", ".netrc", ".profile", ".ssh", ".trash", ".zprofile", ".zsh_history", ".zsh_sessions",
        ".zshenv", ".zshrc",
    ].map { $0.lowercased() })

    /// Caches, logs and temporary folders macOS keeps without `com.apple.` in the name.
    static let unprefixedAppleNames: Set<String> = Set([
        "AMSDataMigratorTool", "AppTranslocation", "askpermissiond", "Baseband", "Bionic", "CloudKit", "CoreSimulator",
        "DiagnosticReports", "FamilyCircle", "familycircled", "GameStoreKit", "geod", "GeoServices", "icloudmailagent", "JetPackCache", "JetPackResourceBundles", "knowledge-agent", "mbuseragent", "PassKit", "PrivacyPreservingMeasurement",
        "SiriEntityCache", "SiriTTSService", "ssu", "TemporaryItems",
    ].map { $0.lowercased() })

    /// Folders where tools keep downloaded AI models.
    static let modelFolders: Set<String> = [
        "chroma", "clip", "gpt4all", "huggingface", "kagglehub", "llama.cpp", "lm-studio", "modelscope", "ollama", "suno", "torch", "whisper",
    ]
}
