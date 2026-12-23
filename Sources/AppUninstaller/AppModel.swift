import Foundation
import Observation
import UninstallerCore

@MainActor
@Observable
final class AppModel {
    enum Detail {
        case empty
        case scanning(InstalledApp)
        case unavailable(InstalledApp)
        case review(ScanResult)
        case quitting(ScanResult)
        case moving(ScanResult)
        case finished(UninstallReport)
    }

    enum SidebarItem: Hashable {
        case cleanup
        case app(InstalledApp.ID)
    }

    let cleanup: CleanupModel
    private(set) var isLoading = true
    private(set) var detail: Detail
    private(set) var ticked: Set<FoundItem.ID> = []
    var highlighted: FoundItem.ID?
    private(set) var lacksFullDiskAccess = false
    private(set) var appThatStayedOpen = ""
    var isConfirming = false
    var isShowingQuitFailure = false

    private var installed: [InstalledApp] = []
    private var selected: SidebarItem?
    @ObservationIgnored private var scanTask: Task<Void, Never>?
    private let layout = FileSystemLayout.current()

    init(detail: Detail = .empty) {
        self.detail = detail
        cleanup = CleanupModel()
        if let scan { ticked = scan.preselected }
    }

    init(cleanup: CleanupModel) {
        self.cleanup = cleanup
        detail = .empty
        selected = .cleanup
    }

    /// Every installed app except this one.
    var apps: [InstalledApp] {
        guard let ownID = Bundle.main.bundleIdentifier else { return installed }
        return installed.filter { $0.bundleID != ownID }
    }

    var selection: SidebarItem? {
        get { selected }
        set {
            guard !isBusy, newValue != selected else { return }
            selected = newValue
            startScan()
            if newValue == .cleanup { cleanup.startIfNeeded() }
        }
    }

    private var selectedID: InstalledApp.ID? {
        if case .app(let id) = selected { id } else { nil }
    }

    var isRemoving: Bool { removalStep != nil }
    /// Files are on their way to the Trash, so the sidebar has to wait.
    var isBusy: Bool { isRemoving || cleanup.isMoving }

    var removalStep: String? {
        switch detail {
        case .quitting(let scan):
            return "Quitting \(scan.app.name)"
        case .moving(let scan):
            let count = scan.selection(ticked).count
            return "Moving \(count) \(count == 1 ? "item" : "items")"
        default:
            return nil
        }
    }

    /// The files on screen, during review and while they are being moved.
    var scan: ScanResult? {
        switch detail {
        case .review(let scan), .quitting(let scan), .moving(let scan): scan
        default: nil
        }
    }

    var review: ScanResult? {
        if case .review(let scan) = detail { scan } else { nil }
    }

    func load() async {
        isLoading = true
        let finder = AppFinder(layout: layout, signature: CodeSignature.read)
        installed = await offMain { finder.installedApps() }
        isLoading = false
        if let selectedID, !installed.contains(where: { $0.id == selectedID }) { selection = nil }
    }

    func checkFullDiskAccess() async {
        let files = FullDiskAccess.protectedFiles(home: FileManager.default.homeDirectoryForCurrentUser)
        let access = await offMain { FullDiskAccess.check(files) }
        let wasLacking = lacksFullDiskAccess
        lacksFullDiskAccess = access == .denied
        guard wasLacking, access == .granted else { return }
        if review != nil, !isConfirming { startScan() }
        cleanup.rescanAfterAccessWasGranted()
    }

    func isTicked(_ item: FoundItem) -> Bool {
        item.reason == .application || ticked.contains(item.id)
    }

    func setTicked(_ isTicked: Bool, _ item: FoundItem) {
        if isTicked { ticked.insert(item.id) } else { ticked.remove(item.id) }
    }

    /// Returns false when there is nothing to toggle.
    func toggleHighlighted() -> Bool {
        guard let item = review?.leftovers.first(where: { $0.id == highlighted }) else { return false }
        setTicked(!isTicked(item), item)
        return true
    }

    var highlightedURL: URL? {
        selected == .cleanup ? cleanup.highlightedURL : highlighted.map { URL(fileURLWithPath: $0) }
    }

    func showHighlightedInFinder() {
        if let highlightedURL { Finder.show(highlightedURL) }
    }

    /// Removes exactly what `scan` showed, and only while it is still the one on screen.
    func remove(_ scan: ScanResult) {
        guard let review, review.app.id == scan.app.id else { return }
        isConfirming = false
        detail = .quitting(scan)
        let selected = ticked
        Task { await remove(scan, selected: selected) }
    }

    func dismissReport() {
        guard case .finished = detail else { return }
        detail = .empty
    }

    func dismissCleanupReport() {
        cleanup.dismissReport()
        selection = nil
    }

    private func remove(_ scan: ScanResult, selected: Set<FoundItem.ID>) async {
        guard await RunningApp.quit(scan.app) else {
            detail = .review(scan)
            appThatStayedOpen = scan.app.name
            isShowingQuitFailure = true
            return
        }
        detail = .moving(scan)
        let uninstaller = Uninstaller(trash: MacTrash(canAskForPassword: true), unloadAgent: unloadLaunchAgent)
        let report = await offMain { uninstaller.uninstall(scan, selected: selected) }

        if !report.stoppedAtApplication { installed.removeAll { $0.id == scan.app.id } }
        selected = nil
        highlighted = nil
        detail = .finished(report)
        await load()
    }

    private func startScan() {
        scanTask?.cancel()
        isConfirming = false
        ticked = []
        highlighted = nil
        guard let app = installed.first(where: { $0.id == selectedID }) else {
            detail = .empty
            return
        }
        detail = .scanning(app)
        let scanner = LeftoverScanner(layout: layout)
        let installed = installed
        scanTask = Task {
            // Holding an arrow key passes over many apps. Scan only the one it stops on.
            try? await Task.sleep(for: .milliseconds(150))
            guard !Task.isCancelled else { return }
            let result = await offMain { scanner.scan(app, installed: installed) }
            guard !Task.isCancelled else { return }
            guard let result else {
                detail = .unavailable(app)
                return
            }
            ticked = result.preselected
            detail = .review(result)
        }
    }
}
