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
    /// The app and the ticked leftovers, which is what a removal moves.
    func selection(_ ticked: Set<FoundItem.ID>) -> [FoundItem] {
        [application] + leftovers.filter { ticked.contains($0.id) }
    }
}

extension [FoundItem] {
    var totalSize: Int64 { reduce(0) { $0 + $1.size } }
    var summary: String { "\(count) \(count == 1 ? "item" : "items"), \(totalSize.fileSize)" }
}
