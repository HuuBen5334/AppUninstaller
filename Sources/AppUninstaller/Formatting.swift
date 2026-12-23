import Foundation
import UninstallerCore

extension Int64 {
    var fileSize: String { formatted(.byteCount(style: .file)) }
}

extension URL {
    var abbreviatedParent: String {
        (deletingLastPathComponent().path as NSString).abbreviatingWithTildeInPath
    }
}

extension ScanResult {
    var preselected: Set<FoundItem.ID> { Set(leftovers.filter(\.isPreselected).map(\.id)) }

    /// The app and the ticked leftovers, which is what a removal moves.
    func selection(_ ticked: Set<FoundItem.ID>) -> [FoundItem] {
        [application] + leftovers.filter { ticked.contains($0.id) }
    }
}

extension [FoundItem] {
    var totalSize: Int64 { reduce(0) { $0 + $1.size } }
    var summary: String { "\(totalSize.fileSize) in \(count) \(count == 1 ? "item" : "items")" }
}
