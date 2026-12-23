import Foundation

public enum RemovalOutcome: Hashable, Sendable {
    case movedToTrash
    case failed(String)
}

/// Moves items to the Trash and reports on every one of them.
public protocol Trash: Sendable {
    func move(_ items: [RemovableItem]) -> [RemovableItem: RemovalOutcome]
}

public struct UninstallReport: Sendable {
    public struct Entry: Identifiable, Sendable {
        public let found: FoundItem
        public let outcome: RemovalOutcome
        public var id: String { found.id }
    }

    public let app: InstalledApp
    public let entries: [Entry]
    /// Set when the app could not be removed, so its files were deliberately left alone.
    public let stoppedAtApplication: Bool

    public var removed: [Entry] { entries.filter { $0.outcome == .movedToTrash } }
    public var failed: [Entry] { entries.filter { $0.outcome != .movedToTrash } }
    /// Jobs loaded by the system keep running until the next restart.
    public var needsRestart: Bool {
        removed.contains { ["LaunchDaemons", "PrivilegedHelperTools"].contains($0.found.url.deletingLastPathComponent().lastPathComponent) }
    }
}

public struct Uninstaller: Sendable {
    let trash: any Trash
    let unloadAgent: @Sendable (URL) -> Void

    public init(trash: any Trash, unloadAgent: @escaping @Sendable (URL) -> Void) {
        self.trash = trash
        self.unloadAgent = unloadAgent
    }

    /// The app goes first: if that fails or is cancelled, none of its files are touched.
    public func uninstall(_ scan: ScanResult, selected: Set<FoundItem.ID>) -> UninstallReport {
        let first = move([scan.application])
        guard first.allSatisfy({ $0.outcome == .movedToTrash }) else {
            return UninstallReport(app: scan.app, entries: first, stoppedAtApplication: true)
        }
        let leftovers = scan.leftovers.filter { selected.contains($0.id) }
        for agent in leftovers where agent.url.deletingLastPathComponent().lastPathComponent == "LaunchAgents" {
            unloadAgent(agent.url)
        }
        return UninstallReport(app: scan.app, entries: first + move(leftovers), stoppedAtApplication: false)
    }

    private func move(_ items: [FoundItem]) -> [UninstallReport.Entry] {
        guard !items.isEmpty else { return [] }
        let outcomes = trash.move(items.map(\.item))
        return items.map { .init(found: $0, outcome: outcomes[$0.item] ?? .failed("No result was reported.")) }
    }
}
