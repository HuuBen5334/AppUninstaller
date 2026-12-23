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
        return layout.applicationFolders
            .flatMap { bundles(in: $0, depth: 2) }
            .compactMap { InstalledApp(bundle: $0, signature: signature) }
            .filter { policy.application($0) != nil }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    private func bundles(in folder: URL, depth: Int) -> [URL] {
        guard depth > 0 else { return [] }
        return directoryEntries(folder).flatMap { entry -> [URL] in
            guard fileKind(entry) == .directory else { return [] }
            return entry.pathExtension == "app" ? [entry] : bundles(in: entry, depth: depth - 1)
        }
    }
}

enum FileKind { case directory, link, other }

func fileKind(_ url: URL) -> FileKind? {
    var status = stat()
    guard lstat(url.path, &status) == 0 else { return nil }
    switch status.st_mode & S_IFMT {
    case S_IFDIR: return .directory
    case S_IFLNK: return .link
    default: return .other
    }
}

/// Space used on disk, without following links.
func diskUsage(_ url: URL) -> Int64 {
    func blocks(_ path: String) -> Int64 {
        var status = stat()
        return lstat(path, &status) == 0 ? Int64(status.st_blocks) * 512 : 0
    }
    var total = blocks(url.path)
    guard fileKind(url) == .directory, let children = FileManager.default.enumerator(atPath: url.path) else { return total }
    while let child = children.nextObject() as? String { total += blocks(url.path + "/" + child) }
    return total
}
