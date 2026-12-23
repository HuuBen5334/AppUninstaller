import Foundation

public struct CleanupItem: RemovableFile {
    public let item: RemovableItem
    public let kind: CleanupKind
    /// Installed apps the item belongs to. It can only be removed while all of them are closed.
    public let owners: [InstalledApp]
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
        var owners: [InstalledApp] = []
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
            let owners = apps.filter { $0.bundleID != nil && $0.bundleID == cache.appID }
            found += [Candidate(url: cache.url, kind: .developerCache, owners: owners)].compactMap(measure)
        }
        scan(folders.temporary) { [Candidate(url: $0, kind: .temporary, owners: owners(of: $0, among: apps))] }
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
        return CleanupItem(item: item, kind: candidate.kind, owners: candidate.owners, size: reading.size, lastActivity: reading.newest)
    }

    private func cache(at url: URL, apps: [InstalledApp]) -> [Candidate] {
        let owners = owners(of: url, among: apps)
        guard owners.isEmpty else {
            return owners.contains(where: \.isFromApple) ? [] : [Candidate(url: url, kind: .appCache, owners: owners)]
        }
        let vendorApps = apps.filter { $0.vendorKey == normalizedName(url.lastPathComponent) }
        let parts = fileKind(url) == .directory && !vendorApps.isEmpty ? directoryEntries(url) : []
        let owned = parts.map { part in (part, vendorApps.filter { $0.claimsInVendorFolder(part) }) }
        guard owned.contains(where: { !$1.isEmpty }) else { return [Candidate(url: url, kind: .unknownCache)] }
        return owned.map { Candidate(url: $0, kind: $1.isEmpty ? .unknownCache : .appCache, owners: $1) }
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
