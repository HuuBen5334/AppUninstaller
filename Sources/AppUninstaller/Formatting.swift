import Foundation
import UninstallerCore

extension Int64 {
    var fileSize: String { formatted(.byteCount(style: .file, spellsOutZero: false)) }
}

extension Int {
    var items: String { "\(self) \(self == 1 ? "item" : "items")" }
}

extension URL {
    var abbreviatedParent: String {
        (deletingLastPathComponent().path as NSString).abbreviatingWithTildeInPath
    }

    /// The account's temporary folder has a long random path that says nothing.
    var scanLabel: String {
        let short = (path as NSString).abbreviatingWithTildeInPath
        return short.hasPrefix("~") ? short : "temporary files"
    }
}

extension ScanResult {
    var preselected: Set<FoundItem.ID> { Set(leftovers.filter(\.isPreselected).map(\.id)) }

    /// The app and the ticked leftovers, which is what a removal moves.
    func selection(_ ticked: Set<FoundItem.ID>) -> [FoundItem] {
        [application] + leftovers.filter { ticked.contains($0.id) }
    }
}

protocol Sized {
    var size: Int64 { get }
}

extension FoundItem: Sized {}
extension CleanupItem: Sized {}
extension FileRowContent: Sized {}

extension Collection where Element: Sized {
    var totalSize: Int64 { reduce(0) { $0 + $1.size } }
    var summary: String { "\(totalSize.fileSize) in \(count.items)" }
}

extension FoundItem {
    var sharing: String? {
        sharedWith.isEmpty ? nil : "May also belong to \(sharedWith.formatted(.list(type: .and)))."
    }

    var spokenLabel: String {
        [url.lastPathComponent, url.abbreviatedParent, reason.explanation, sharing, size.fileSize]
            .compactMap { $0 }
            .joined(separator: ", ")
    }

    var rowContent: FileRowContent {
        FileRowContent(
            url: url, name: url.lastPathComponent, size: size, note: sharing, details: "\(category.rawValue). \(reason.explanation).",
            showsFolderWhenCompact: !isPreselected && reason != .application
        )
    }
}

extension CleanupItem {
    func rowContent(openOwners: [String] = []) -> FileRowContent {
        let owner = owners.isEmpty ? nil : "\(kind == .unknownCache ? "May belong" : "Belongs") to \(owners.map(\.name).formatted(.list(type: .and)))."
        let date = "Last \(kind == .oldDownload ? "used" : "changed") \(lastActivity.formatted(date: .abbreviated, time: .omitted))."
        return FileRowContent(
            url: url, name: name, size: size,
            note: openOwners.isEmpty ? nil : "\(openOwners.formatted(.list(type: .and))) \(openOwners.count == 1 ? "is" : "are") open. Quit to tick this.",
            details: [owner, kind.explanation + ".", date].compactMap { $0 }.joined(separator: " "),
            showsFolderWhenCompact: kind == .unknownCache
        )
    }

    func spokenLabel(note: String?) -> String {
        [name, url.abbreviatedParent, kind.explanation, note, size.fileSize]
            .compactMap { $0 }
            .joined(separator: ", ")
    }
}
