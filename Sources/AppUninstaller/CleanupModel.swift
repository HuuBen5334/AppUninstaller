import Foundation
import Observation
import UninstallerCore

@MainActor
@Observable
final class CleanupModel {
    enum Phase {
        case idle
        /// The folder being read, once there is one.
        case scanning(URL?)
        case review(CleanupScan)
        case moving(CleanupScan)
        case finished(CleanupReport)
    }

    enum Row: Hashable {
        case group(CleanupKind)
        case item(CleanupItem.ID)
    }

    private(set) var phase: Phase
    private(set) var ticked: Set<CleanupItem.ID> = []
    private(set) var openApps: Set<InstalledApp.ID>
    private(set) var openGroups = Set(CleanupKind.allCases.filter(\.needsDecision))
    var highlighted: Row?
    var isConfirming = false

    @ObservationIgnored private var scanTask: Task<Void, Never>?
    private let layout = FileSystemLayout.current()

    init(phase: Phase = .idle, openApps: Set<InstalledApp.ID> = []) {
        self.phase = phase
        self.openApps = openApps
        if let scan { ticked = preselected(in: scan) }
    }

    /// The files on screen, during review and while they are being moved.
    var scan: CleanupScan? {
        switch phase {
        case .review(let scan), .moving(let scan): scan
        default: nil
        }
    }

    var isMoving: Bool {
        if case .moving = phase { true } else { false }
    }

    var selection: [CleanupItem] { scan?.items.filter { isTicked($0) } ?? [] }

    var highlightedURL: URL? {
        guard case .item(let id) = highlighted else { return nil }
        return URL(fileURLWithPath: id)
    }

    func startIfNeeded() {
        if case .idle = phase { startScan() }
    }

    func startScan() {
        guard !isMoving else { return }
        scanTask?.cancel()
        isConfirming = false
        highlighted = nil
        ticked = []
        phase = .scanning(nil)
        let scanner = CleanupScanner(layout: layout)
        let (folders, progress) = AsyncStream.makeStream(of: URL.self)
        scanTask = Task {
            async let result = offMain {
                defer { progress.finish() }
                return scanner.scan { progress.yield($0) }
            }
            for await folder in folders where !Task.isCancelled { phase = .scanning(folder) }
            let scan = await result
            guard !Task.isCancelled else { return }
            openApps = Self.openOwners(in: scan)
            ticked = preselected(in: scan)
            phase = .review(scan)
        }
    }

    /// Unticks the caches of apps that were opened since the scan.
    func refreshOpenApps() {
        guard let scan, !isMoving else { return }
        openApps = Self.openOwners(in: scan)
        ticked.subtract(scan.items.filter { isInUse($0) }.map(\.id))
    }

    func rescanAfterAccessWasGranted() {
        if case .review = phase, !isConfirming { startScan() }
    }

    func isInUse(_ item: CleanupItem) -> Bool { !openOwners(of: item).isEmpty }

    func openOwners(of item: CleanupItem) -> [String] {
        item.owners.filter { openApps.contains($0.id) }.map(\.name)
    }

    func isTicked(_ item: CleanupItem) -> Bool { ticked.contains(item.id) }

    func setTicked(_ isTicked: Bool, _ item: CleanupItem) {
        guard !isInUse(item) else { return }
        if isTicked { ticked.insert(item.id) } else { ticked.remove(item.id) }
    }

    func setOpen(_ isOpen: Bool, _ kind: CleanupKind) {
        if isOpen { openGroups.insert(kind) } else { openGroups.remove(kind) }
    }

    /// Returns false when there is nothing to toggle.
    func toggleHighlighted() -> Bool {
        guard case .review(let scan) = phase, let highlighted else { return false }
        let items = switch highlighted {
        case .group(let kind): scan.items.filter { $0.kind == kind && !isInUse($0) }
        case .item(let id): scan.items.filter { $0.id == id && !isInUse($0) }
        }
        guard !items.isEmpty else { return false }
        let shouldTick = !items.allSatisfy { isTicked($0) }
        items.forEach { setTicked(shouldTick, $0) }
        return true
    }

    /// Opens or closes the highlighted group. Returns false when a file is highlighted, or nothing.
    func setHighlightedGroupOpen(_ isOpen: Bool) -> Bool {
        guard case .group(let kind) = highlighted else { return false }
        setOpen(isOpen, kind)
        return true
    }

    func confirm() {
        refreshOpenApps()
        isConfirming = !selection.isEmpty
    }

    func moveTicked() {
        guard case .review(let scan) = phase else { return }
        isConfirming = false
        let items = selection
        let openNow = Self.openOwners(in: scan)
        let cleaner = Cleaner(layout: layout, trash: MacTrash(canAskForPassword: false))
        phase = .moving(scan)
        Task {
            let report = await offMain { cleaner.clean(items, openApps: openNow) }
            highlighted = nil
            ticked = []
            phase = .finished(report)
        }
    }

    func dismissReport() {
        guard case .finished = phase else { return }
        phase = .idle
    }

    private func preselected(in scan: CleanupScan) -> Set<CleanupItem.ID> {
        Set(scan.items.filter { !$0.kind.needsDecision && !isInUse($0) }.map(\.id))
    }

    private static func openOwners(in scan: CleanupScan) -> Set<InstalledApp.ID> {
        Set(Set(scan.items.flatMap(\.owners)).filter { RunningApp.isOpen($0) }.map(\.id))
    }
}
