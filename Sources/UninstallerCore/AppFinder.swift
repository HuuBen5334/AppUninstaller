import Foundation

public struct AppFinder: Sendable {
    let layout: FileSystemLayout
    let signature: @Sendable (URL) -> CodeSignature

    public init(layout: FileSystemLayout, signature: @escaping @Sendable (URL) -> CodeSignature) {
        self.layout = layout
        self.signature = signature
    }

    /// Apps in the Applications folders and one level of subfolders. Links and system-protected apps are left out.
    public func installedApps() -> [InstalledApp] {
        let policy = RemovalPolicy(layout: layout)
        var seen: Set<String> = []
        let found = layout.applicationFolders
            .flatMap { bundles(in: $0, depth: 2) }
            .filter { seen.insert($0.resolvingSymlinksInPath().path).inserted }
        return read(found)
            .filter { policy.application($0) != nil }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    /// Apps that are not offered for removal but still own files: system apps, linked apps and deeply nested ones.
    func unlistedApps(besides listed: [InstalledApp]) -> [InstalledApp] {
        var seen = Set(listed.map { $0.url.resolvingSymlinksInPath().path })
        let nested = layout.applicationFolders.flatMap { bundles(in: $0, depth: 4, followingLinks: true) }
        let system = layout.systemApplicationFolders.flatMap { bundles(in: $0, depth: 2) }
        return read((nested + system).filter { seen.insert($0.resolvingSymlinksInPath().path).inserted })
    }

    private func read(_ bundles: [URL]) -> [InstalledApp] {
        concurrentMap(bundles) { InstalledApp(bundle: $0, signature: signature) }.compactMap { $0 }
    }

    private func bundles(in folder: URL, depth: Int, followingLinks: Bool = false) -> [URL] {
        guard depth > 0 else { return [] }
        return directoryEntries(folder).flatMap { entry -> [URL] in
            let kind = fileKind(entry)
            guard kind == .directory || (followingLinks && kind == .link) else { return [] }
            if entry.pathExtension == "app" { return [entry] }
            return bundles(in: entry, depth: kind == .link ? 1 : depth - 1, followingLinks: followingLinks)
        }
    }
}
