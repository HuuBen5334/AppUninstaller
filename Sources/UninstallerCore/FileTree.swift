import Foundation

enum FileKind { case directory, file, link, other }

func fileKind(_ url: URL) -> FileKind? {
    var status = stat()
    return lstat(url.path, &status) == 0 ? FileKind(status) : nil
}

extension FileKind {
    init(_ status: stat) {
        switch status.st_mode & S_IFMT {
        case S_IFDIR: self = .directory
        case S_IFREG: self = .file
        case S_IFLNK: self = .link
        default: self = .other
        }
    }
}

/// Visits an item and everything inside it, without following links.
/// Returns false when `visit` stopped the walk or part of the tree could not be read.
@discardableResult
func walkTree(_ url: URL, _ visit: (_ status: stat, _ path: () -> String) -> Bool) -> Bool {
    var status = stat()
    guard lstat(url.path, &status) == 0, visit(status, { url.path }) else { return false }
    guard FileKind(status) == .directory, let nameOffset = MemoryLayout<dirent>.offset(of: \.d_name) else { return true }

    var isComplete = true
    var pending = [url.path]
    while let folder = pending.popLast() {
        guard let stream = opendir(folder) else {
            isComplete = false
            continue
        }
        defer { closedir(stream) }
        while let entry = readdir(stream) {
            let name = UnsafeRawPointer(entry).advanced(by: nameOffset).assumingMemoryBound(to: CChar.self)
            guard strcmp(name, ".") != 0, strcmp(name, "..") != 0 else { continue }
            guard fstatat(dirfd(stream), name, &status, AT_SYMLINK_NOFOLLOW) == 0 else {
                isComplete = false
                continue
            }
            guard visit(status, { folder + "/" + String(cString: name) }) else { return false }
            if FileKind(status) == .directory { pending.append(folder + "/" + String(cString: name)) }
        }
    }
    return isComplete
}

/// Space used on disk, without following links.
func diskUsage(_ url: URL) -> Int64 {
    var total: Int64 = 0
    walkTree(url) { status, _ in
        total += Int64(status.st_blocks) * 512
        return true
    }
    return total
}

/// Maps in parallel, keeping the order. Blocks until every element is done.
func concurrentMap<Input: Sendable, Output: Sendable>(_ input: [Input], _ transform: @Sendable (Input) -> Output) -> [Output] {
    Array(unsafeUninitializedCapacity: input.count) { buffer, count in
        // Each iteration initialises only its own slot.
        nonisolated(unsafe) let slots = buffer
        DispatchQueue.concurrentPerform(iterations: input.count) { index in
            slots.initializeElement(at: index, to: transform(input[index]))
        }
        count = input.count
    }
}
