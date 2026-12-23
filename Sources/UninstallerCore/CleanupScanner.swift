import Foundation

/// An app that may be using a file. The bundle ID finds it even when another copy of the app is the one running.
public struct FileOwner: Hashable, Sendable {
    public let name: String
    public let bundleID: String?
    /// Where the app is, for the rare app without a bundle ID.
    public let path: String?

    init(name: String, bundleID: String) {
        self.name = name
        self.bundleID = bundleID
        path = nil
    }

    init(_ app: InstalledApp) {
        name = app.name
        bundleID = app.bundleID
        path = app.url.path
    }
}

public struct CleanupItem: RemovableFile {
    public let item: RemovableItem
    /// The file name, or the tool a developer cache belongs to.
    public let name: String
    public let kind: CleanupKind
    /// Apps the item belongs to, or may belong to. It can only be removed while all of them are closed.
    public let owners: [FileOwner]
    public let size: Int64
    public let lastActivity: Date
}

public struct CleanupScan: Sendable {
    public let items: [CleanupItem]
    /// Folders that exist but could not be read, so their contents are unknown.
    public let unreadable: [URL]
    public let finishedAt: Date

    public init(items: [CleanupItem], unreadable: [URL], finishedAt: Date) {
        self.items = items
        self.unreadable = unreadable
        self.finishedAt = finishedAt
    }
}

public struct CleanupScanner: Sendable {
    private struct Candidate: Sendable {
        let url: URL
        let kind: CleanupKind
        var owners: [FileOwner] = []
        var tool: String?
    }

    let layout: FileSystemLayout
    let clock: FileClock
    let policy: RemovalPolicy

    public init(layout: FileSystemLayout) {
        self.init(layout: layout, clock: FileClock())
    }

    init(layout: FileSystemLayout, clock: FileClock) {
        self.layout = layout
        self.clock = clock
        self.policy = RemovalPolicy(layout: layout)
    }

    /// Calls `onFolder` with each folder just before reading it.
    public func scan(onFolder: (URL) -> Void = { _ in }) -> CleanupScan {
        let folders = layout.cleanup
        let finder = AppFinder(layout: layout) { _ in CodeSignature() }
        let listed = finder.installedApps()
        let apps = listed + finder.unlistedApps(besides: listed)
        var found: [CleanupItem] = []
        var unreadable: [URL] = []

        func scan(_ folder: URL?, _ candidates: @Sendable (URL) -> [Candidate]) {
            guard let folder, policy.isRealFolder(folder) else { return }
            onFolder(folder)
            guard let names = try? FileManager.default.contentsOfDirectory(atPath: folder.path) else {
                unreadable.append(folder)
                return
            }
            let entries = names.filter { !$0.hasPrefix(".") }.sorted().map(folder.appendingPathComponent)
                .filter { $0.path != folders.crashReports.path }
            found += concurrentMap(entries) { candidates($0).compactMap(measure) }.joined()
        }

        scan(folders.caches) { cache(at: $0, apps: apps) }
        scan(folders.toolCaches) { [Candidate(url: $0, kind: .unknownCache)] }
        for cache in folders.developerCaches {
            onFolder(cache.url)
            let owners = [cache.app].compactMap { $0 }
            found += [Candidate(url: cache.url, kind: .developerCache, owners: owners, tool: cache.tool)].compactMap(measure)
        }
        scan(folders.temporary) { [Candidate(url: $0, kind: .temporary, owners: owners(of: $0, among: apps).map(FileOwner.init))] }
        scan(folders.logs) { logs(at: $0) }
        scan(folders.crashReports) { [Candidate(url: $0, kind: .log)] }
        scan(folders.downloads) { url in [.oldDownload, .partialDownload].map { Candidate(url: url, kind: $0) } }

        return CleanupScan(
            items: found.sorted { ($0.size, $1.url.path) > ($1.size, $0.url.path) },
            unreadable: unreadable,
            finishedAt: clock.now()
        )
    }

    private func measure(_ candidate: Candidate) -> CleanupItem? {
        guard let (item, reading) = policy.cleanup(candidate.url, as: candidate.kind, clock: clock), reading.size > 0 else { return nil }
        return CleanupItem(
            item: item, name: candidate.tool ?? candidate.url.lastPathComponent, kind: candidate.kind,
            owners: candidate.owners, size: reading.size, lastActivity: reading.newest
        )
    }

    private func cache(at url: URL, apps: [InstalledApp]) -> [Candidate] {
        let owners = owners(of: url, among: apps)
        guard owners.isEmpty else {
            return owners.contains(where: \.isFromApple) ? [] : [Candidate(url: url, kind: .appCache, owners: owners.map(FileOwner.init))]
        }
        let vendorApps = apps.filter { $0.vendorKey == normalizedName(url.lastPathComponent) }
        let parts = fileKind(url) == .directory && !vendorApps.isEmpty ? directoryEntries(url) : []
        let owned = parts.map { part in (part, vendorApps.filter { $0.claimsInVendorFolder(part) }) }
        let vendorOwners = vendorApps.map(FileOwner.init)
        guard owned.contains(where: { !$1.isEmpty }) else {
            return [Candidate(url: url, kind: .unknownCache, owners: vendorOwners)]
        }
        return owned.map { part, apps in
            apps.isEmpty
                ? Candidate(url: part, kind: .unknownCache, owners: vendorOwners)
                : Candidate(url: part, kind: .appCache, owners: apps.map(FileOwner.init))
        }
    }

    /// The apps whose ID fits the name best, or else the apps with that name.
    private func owners(of url: URL, among apps: [InstalledApp]) -> [InstalledApp] {
        let lengths = apps.map { $0.identifierLength(of: url) ?? 0 }
        if let best = lengths.max(), best > 0 {
            return zip(apps, lengths).filter { $1 == best }.map(\.0)
        }
        let key = InstalledApp.nameKey(url.lastPathComponent)
        return apps.filter { $0.nameKeys.contains(key) }
    }

    /// A log folder that is still in use can hold old files next to the current one.
    private func logs(at url: URL) -> [Candidate] {
        let whole = Candidate(url: url, kind: .log)
        guard fileKind(url) == .directory, policy.cleanup(url, as: .log, clock: clock) == nil else { return [whole] }
        return directoryEntries(url).map { Candidate(url: $0, kind: .log) }
    }
}
