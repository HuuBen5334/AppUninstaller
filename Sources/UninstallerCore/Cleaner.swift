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

    /// Checks each item again right before moving it, and leaves the ones that no longer qualify.
    public func clean(_ items: [CleanupItem], isOpen: (FileOwner) -> Bool) -> CleanupReport {
        CleanupReport(entries: items.map { .init(found: $0, outcome: clean($0, isOpen: isOpen)) })
    }

    private func clean(_ item: CleanupItem, isOpen: (FileOwner) -> Bool) -> RemovalOutcome {
        guard let (removable, _) = policy.cleanup(item.url, as: item.kind, clock: clock) else {
            return .failed(fileKind(item.url) == nil ? "It was already gone." : "It changed after the scan.")
        }
        if let owner = item.owners.first(where: isOpen) { return .failed("\(owner.name) is open.") }
        return trash.move([removable])[removable] ?? .failed("No result was reported.")
    }
}
