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

/// Maps in parallel, keeping the order. Blocks until every element is done.
private func concurrentMap<Input: Sendable, Output: Sendable>(_ input: [Input], _ transform: @Sendable (Input) -> Output) -> [Output] {
    Array(unsafeUninitializedCapacity: input.count) { buffer, count in
        // Each iteration initialises only its own slot.
        nonisolated(unsafe) let slots = buffer
        DispatchQueue.concurrentPerform(iterations: input.count) { index in
            slots.initializeElement(at: index, to: transform(input[index]))
        }
        count = input.count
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
    var status = stat()
    guard lstat(url.path, &status) == 0 else { return 0 }
    var total = Int64(status.st_blocks) * 512
    guard status.st_mode & S_IFMT == S_IFDIR, let nameOffset = MemoryLayout<dirent>.offset(of: \.d_name) else { return total }

    var pending = [url.path]
    while let folder = pending.popLast() {
        guard let stream = opendir(folder) else { continue }
        defer { closedir(stream) }
        while let entry = readdir(stream) {
            let name = UnsafeRawPointer(entry).advanced(by: nameOffset).assumingMemoryBound(to: CChar.self)
            guard strcmp(name, ".") != 0, strcmp(name, "..") != 0,
                  fstatat(dirfd(stream), name, &status, AT_SYMLINK_NOFOLLOW) == 0 else { continue }
            total += Int64(status.st_blocks) * 512
            if status.st_mode & S_IFMT == S_IFDIR { pending.append(folder + "/" + String(cString: name)) }
        }
    }
    return total
}
