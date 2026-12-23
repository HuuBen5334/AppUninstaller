import Foundation
import UninstallerCore

/// What the result screen says, whether an app was removed or files were cleaned up.
struct ReportContent {
    struct Entry: Identifiable {
        let file: FileRowContent
        let failure: String?
        var id: String { file.url.path }

        init(_ file: FileRowContent, _ outcome: RemovalOutcome) {
            self.file = file
            failure = if case .failed(let reason) = outcome { reason } else { nil }
        }
    }

    let title: String
    let detail: String?
    let note: String?
    let entries: [Entry]

    var moved: [Entry] { entries.filter { $0.failure == nil } }
    var failed: [Entry] { entries.filter { $0.failure != nil } }
}

extension ReportContent {
    init(_ report: UninstallReport) {
        let failures = report.failed.count
        title = report.stoppedAtApplication
            ? "\(report.app.name) was not moved"
            : "\(report.app.name) moved to Trash, \(report.removed.map(\.found).totalSize.fileSize)"
        if report.stoppedAtApplication {
            detail = "Its other files were left in place."
        } else {
            detail = failures == 0 ? nil : "\(failures) \(failures == 1 ? "file" : "files") could not be moved."
        }
        note = report.needsRestart ? "Restart your Mac to stop its background items." : nil
        entries = report.entries.map { Entry($0.found.rowContent, $0.outcome) }
    }

    init(_ report: CleanupReport) {
        let failures = report.failed.count
        title = report.removed.isEmpty ? "Nothing was moved" : "\(report.removed.map(\.found).totalSize.fileSize) moved to Trash"
        detail = failures == 0 ? nil : "\(failures) \(failures == 1 ? "item was" : "items were") left in place."
        note = report.removed.isEmpty ? nil : "Empty the Trash to free the space."
        entries = report.entries.map { Entry($0.found.rowContent(), $0.outcome) }
    }
}
