import Foundation

public struct CleanupReport: Sendable {
    public struct Entry: Sendable {
        public let found: CleanupItem
        public let outcome: RemovalOutcome

        public init(found: CleanupItem, outcome: RemovalOutcome) {
            self.found = found
            self.outcome = outcome
        }
    }

    public let entries: [Entry]

    public init(entries: [Entry]) {
        self.entries = entries
    }

    public var removed: [Entry] { entries.filter { $0.outcome == .movedToTrash } }
    public var failed: [Entry] { entries.filter { $0.outcome != .movedToTrash } }
}

public struct Cleaner: Sendable {
    let policy: RemovalPolicy
    let clock: FileClock
    let trash: any Trash

    public init(layout: FileSystemLayout, trash: any Trash) {
        self.init(layout: layout, trash: trash, clock: FileClock())
    }

    init(layout: FileSystemLayout, trash: any Trash, clock: FileClock) {
        self.policy = RemovalPolicy(layout: layout)
        self.clock = clock
        self.trash = trash
    }

    /// Checks every item again, then moves the ones that still qualify.
    public func clean(_ items: [CleanupItem], openApps: Set<InstalledApp.ID>) -> CleanupReport {
        var refusals: [CleanupItem.ID: String] = [:]
        var approved: [CleanupItem.ID: RemovableItem] = [:]
        for item in items {
            if let app = item.owners.first(where: { openApps.contains($0.id) }) {
                refusals[item.id] = "\(app.name) is open."
            } else if let (removable, _) = policy.cleanup(item.url, as: item.kind, clock: clock) {
                approved[item.id] = removable
            } else {
                refusals[item.id] = fileKind(item.url) == nil ? "It was already gone." : "It changed after the scan."
            }
        }
        let outcomes = trash.move(items.compactMap { approved[$0.id] })
        return CleanupReport(entries: items.map { item in
            let outcome = approved[item.id].map { outcomes[$0] ?? .failed("No result was reported.") }
            return .init(found: item, outcome: outcome ?? .failed(refusals[item.id] ?? "It could not be checked."))
        })
    }
}
