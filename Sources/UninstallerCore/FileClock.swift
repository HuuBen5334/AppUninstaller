import Foundation
#if os(macOS)
import CoreServices
#endif

/// Tells how long files have been left alone.
struct FileClock: Sendable {
    var now: @Sendable () -> Date = { Date() }
    /// When an app last opened the file at this path, if macOS noted it.
    var lastOpened: @Sendable (String) -> Date? = FileClock.lastOpened
    /// When the item was added to its folder or last used, according to macOS.
    var recorded: @Sendable (URL) -> [Date] = FileClock.recorded

    struct Reading {
        let size: Int64
        let newest: Date
    }

    /// Measures an item, or returns nil when it is too recent for its kind or cannot be judged.
    func read(_ url: URL, as kind: CleanupKind) -> Reading? {
        let cutoff = kind.minimumAge.map { now().addingTimeInterval(-$0) }
        let countsOpening = kind == .oldDownload
        var newest = countsOpening ? recorded(url).max() ?? .distantPast : .distantPast
        if let cutoff, newest > cutoff { return nil }
        var parent = stat()
        guard lstat(url.deletingLastPathComponent().path, &parent) == 0 else { return nil }

        var size: Int64 = 0
        var isDisposable = true
        let isComplete = walkTree(url) { status, path in
            // Another device number means a mounted disk or app, whose files live elsewhere.
            isDisposable = status.st_dev == parent.st_dev && !(kind.mayHoldWork && Self.isWork(status, path))
            guard isDisposable else { return false }
            size += Int64(status.st_blocks) * 512
            let type = FileKind(status)
            newest = max(newest, status.modified, status.created)
            // An unpacked or copied file can carry an old date. Only the status date shows when it really arrived.
            if kind == .temporary { newest = max(newest, status.statusChanged) }
            if countsOpening, type == .file { newest = max(newest, status.lastRead) }
            if countsOpening, let opened = lastOpened(path()) { newest = max(newest, opened) }
            guard let cutoff else { return true }
            return newest <= cutoff && type != .other && !status.isStoredOnlyInTheCloud
        }
        guard isDisposable, isComplete || cutoff == nil else { return nil }
        return Reading(size: size, newest: newest)
    }

    /// Some apps keep things in their cache folder that they can't rebuild cheaply, or at all.
    private static func isWork(_ status: stat, _ path: () -> String) -> Bool {
        let path = path()
        let name = String(path[(path.lastIndex(of: "/").map(path.index(after:)) ?? path.startIndex)...])
        if personalNames.contains(name) { return true }
        guard FileKind(status) == .file, status.st_size > 20_000_000 else { return false }
        return name.hasPrefix("ggml-") || modelEndings.contains((name as NSString).pathExtension.lowercased())
    }

    /// Browser profiles hold sign-ins and settings under these names, and JetBrains editors keep file history.
    private static let personalNames: Set<String> = [
        "Cookies", "IndexedDB", "Local Storage", "LocalHistory", "Login Data", "Web Data",
        "cookies.sqlite", "key4.db", "logins.json", "places.sqlite",
    ]
    private static let modelEndings: Set<String> = ["ckpt", "ggml", "gguf", "onnx", "pt", "pth", "safetensors"]

    #if os(macOS)
    static func lastOpened(_ path: String) -> Date? {
        var time = timespec()
        let length = getxattr(path, "com.apple.lastuseddate#PS", &time, MemoryLayout<timespec>.size, 0, XATTR_NOFOLLOW)
        return length == MemoryLayout<timespec>.size ? Date(time) : nil
    }

    static func recorded(_ url: URL) -> [Date] {
        let added = try? url.resourceValues(forKeys: [.addedToDirectoryDateKey]).addedToDirectoryDate
        let used = MDItemCreateWithURL(nil, url as CFURL).flatMap { MDItemCopyAttribute($0, kMDItemLastUsedDate) as? Date }
        return [added, used].compactMap { $0 }
    }
    #else
    static func lastOpened(_ path: String) -> Date? { nil }
    static func recorded(_ url: URL) -> [Date] { [] }
    #endif
}

private extension Date {
    init(_ time: timespec) {
        self.init(timeIntervalSince1970: TimeInterval(time.tv_sec) + TimeInterval(time.tv_nsec) / 1_000_000_000)
    }
}

private extension stat {
    #if canImport(Darwin)
    var modified: Date { Date(st_mtimespec) }
    var created: Date { Date(st_birthtimespec) }
    var statusChanged: Date { Date(st_ctimespec) }
    var lastRead: Date { Date(st_atimespec) }
    /// Removing a placeholder would also remove the file from the cloud.
    var isStoredOnlyInTheCloud: Bool { st_flags & UInt32(SF_DATALESS) != 0 }
    #else
    var modified: Date { Date(st_mtim) }
    var created: Date { .distantPast }
    var statusChanged: Date { Date(st_ctim) }
    var lastRead: Date { Date(st_atim) }
    var isStoredOnlyInTheCloud: Bool { false }
    #endif
}
