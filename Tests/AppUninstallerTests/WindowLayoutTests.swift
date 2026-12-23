#if os(macOS)
import AppKit
import SwiftUI
import Testing
@testable import AppUninstaller
@testable import UninstallerCore

@MainActor
@Suite struct WindowLayoutTests {
    private func sampleScan() throws -> ScanResult {
        let files = FileManager.default
        let root = files.temporaryDirectory.resolvingSymlinksInPath().appendingPathComponent("Layout-\(UUID().uuidString)")
        defer { try? files.removeItem(at: root) }
        let contents = root.appendingPathComponent("Applications/Demo.app/Contents")
        try files.createDirectory(at: contents, withIntermediateDirectories: true)
        let info = ["CFBundleIdentifier": "com.acme.Demo", "CFBundleName": "Demo"]
        try PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0)
            .write(to: contents.appendingPathComponent("Info.plist"))
        let home = root.appendingPathComponent("Users/me")
        for index in 0..<20 {
            let folder = home.appendingPathComponent("Library/Caches/com.acme.Demo.part\(index)")
            try files.createDirectory(at: folder, withIntermediateDirectories: true)
        }
        for name in ["Application Support/Demo", "Logs/Demo"] {
            try files.createDirectory(at: home.appendingPathComponent("Library/\(name)"), withIntermediateDirectories: true)
        }
        let layout = FileSystemLayout(root: root, home: home)
        let app = try #require(AppFinder(layout: layout) { _ in CodeSignature() }.installedApps().first)
        return try #require(LeftoverScanner(layout: layout) { _ in CodeSignature() }.scan(app, installed: [app]))
    }

    private func report(_ scan: ScanResult, failure: String?) -> UninstallReport {
        let entries = ([scan.application] + scan.leftovers).enumerated().map { index, item in
            UninstallReport.Entry(found: item, outcome: failure.map { index % 2 == 1 ? .failed($0) : .movedToTrash } ?? .movedToTrash)
        }
        return UninstallReport(app: scan.app, entries: entries, stoppedAtApplication: false)
    }

    /// A scan with every kind of file, a long name and an open app.
    private func sampleCleanup() throws -> CleanupScan {
        let files = FileManager.default
        let root = files.temporaryDirectory.resolvingSymlinksInPath().appendingPathComponent("Layout-\(UUID().uuidString)")
        defer { try? files.removeItem(at: root) }
        let home = root.appendingPathComponent("Users/me")
        let long = String(repeating: "a very long file name ", count: 8)
        var paths = ["Downloads/\(long).zip", "Downloads/Installer.dmg", "Library/Caches/Mystery/a", ".cache/gh/a", ".npm/_cacache/a",
                     "Library/Caches/com.acme.Demo/a", "Library/Caches/Homebrew/a", "Downloads/film.mkv.crdownload"]
        paths += (0..<20).map { "Library/Logs/app-\($0).log" }
        for path in paths {
            let url = home.appendingPathComponent(path)
            try files.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data(count: 40_000 + path.count * 9_000).write(to: url)
        }
        let contents = root.appendingPathComponent("Applications/Demo.app/Contents")
        try files.createDirectory(at: contents, withIntermediateDirectories: true)
        try PropertyListSerialization.data(fromPropertyList: ["CFBundleIdentifier": "com.acme.Demo"], format: .xml, options: 0)
            .write(to: contents.appendingPathComponent("Info.plist"))
        let clock = FileClock(now: { Date().addingTimeInterval(365 * 24 * 60 * 60) }, lastOpened: { _ in nil }, recorded: { _ in [] })
        let scan = CleanupScanner(layout: FileSystemLayout(root: root, home: home), clock: clock).scan()
        #expect(Set(scan.items.map(\.kind)).count == CleanupKind.allCases.count - 1)
        return scan
    }

    private func report(_ scan: CleanupScan, failure: String?) -> CleanupReport {
        CleanupReport(entries: scan.items.enumerated().map { index, item in
            .init(found: item, outcome: failure.map { index % 2 == 1 ? .failed($0) : .movedToTrash } ?? .movedToTrash)
        })
    }

    struct Setup: CustomTestStringConvertible, Sendable {
        let name: String
        let size: CGSize
        var textScale: CGFloat = 1
        var isDark = false
        var detailOnly = false
        var testDescription: String { name }
    }

    nonisolated static let setups = [
        Setup(name: "smallest-dark", size: CGSize(width: 560, height: 360), isDark: true),
        Setup(name: "default-light", size: CGSize(width: 900, height: 600)),
        Setup(name: "default-dark", size: CGSize(width: 900, height: 600), isDark: true),
        Setup(name: "ultrawide-light", size: CGSize(width: 1800, height: 700)),
        Setup(name: "doubled-text-light", size: CGSize(width: 900, height: 600), textScale: 2),
        Setup(name: "detail-320-dark", size: CGSize(width: 320, height: 480), isDark: true, detailOnly: true),
    ]

    private func overflow(_ state: String, _ model: AppModel, _ setup: Setup) throws -> [String] {
        let window = NSWindow(contentRect: NSRect(origin: .zero, size: setup.size), styleMask: [.titled, .resizable], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.appearance = NSAppearance(named: setup.isDark ? .darkAqua : .aqua)
        let content = setup.detailOnly ? AnyView(DetailView(model: model)) : AnyView(ContentView(model: model))
        let host = NSHostingView(rootView: content.environment(\.textScale, setup.textScale))
        host.sizingOptions = []
        window.contentView = host
        window.setContentSize(setup.size)
        window.orderFrontRegardless()
        RunLoop.main.run(until: Date().addingTimeInterval(0.4))
        host.layoutSubtreeIfNeeded()
        defer { window.close() }
        try saveSnapshot(of: window, name: "\(setup.name)-\(state)")

        var problems: [String] = []
        func visit(_ view: NSView) {
            if view is NSScrollView {
                let frame = view.convert(view.bounds, to: host)
                if !host.bounds.insetBy(dx: -1, dy: -1).contains(frame) { problems.append("\(type(of: view)) \(frame)") }
                return
            }
            view.subviews.forEach(visit)
        }
        visit(host)
        return problems
    }

    /// Saves pictures for a person to look at when LAYOUT_SNAPSHOTS names a folder.
    private func saveSnapshot(of window: NSWindow, name: String) throws {
        guard let folder = ProcessInfo.processInfo.environment["LAYOUT_SNAPSHOTS"] else { return }
        try FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
        let capture = Process()
        capture.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
        capture.arguments = ["-x", "-o", "-l\(window.windowNumber)", "\(folder)/\(name).png"]
        try capture.run()
        capture.waitUntilExit()
    }

    @Test(arguments: setups)
    func everyStateFitsTheWindow(setup: Setup) throws {
        let scan = try sampleScan()
        let partlyUnreadable = ScanResult(
            app: scan.app, application: scan.application, leftovers: scan.leftovers,
            unreadable: [URL(fileURLWithPath: "/Library/Caches")]
        )
        let long = String(repeating: "The item could not be moved because access was denied. ", count: 4)
        let states: [(String, AppModel.Detail)] = [
            ("empty", .empty), ("scanning", .scanning(scan.app)), ("unavailable", .unavailable(scan.app)),
            ("review", .review(scan)), ("unreadable", .review(partlyUnreadable)), ("moving", .moving(scan)),
            ("finished", .finished(report(scan, failure: nil))), ("failed", .finished(report(scan, failure: long))),
        ]
        for (name, state) in states {
            let problems = try overflow(name, AppModel(detail: state), setup)
            #expect(problems.isEmpty, "\(name) in \(setup.name): \(problems)")
        }
    }

    @Test(arguments: setups)
    func everyCleanupStateFitsTheWindow(setup: Setup) throws {
        let scan = try sampleCleanup()
        let nothing = CleanupScan(items: [], unreadable: [URL(fileURLWithPath: "/Users/me/Downloads")], finishedAt: scan.finishedAt)
        let long = String(repeating: "The item could not be moved because access was denied. ", count: 4)
        let openApps = Set(scan.items.flatMap(\.owners).map(\.id))
        let everyGroupOpen = CleanupModel(phase: .review(scan), openApps: openApps)
        CleanupKind.allCases.forEach { everyGroupOpen.setOpen(true, $0) }
        let states: [(String, CleanupModel)] = [
            ("scanning", CleanupModel(phase: .scanning(URL(fileURLWithPath: "/Users/me/Library/Caches")))),
            ("review", CleanupModel(phase: .review(scan))), ("groups-open", everyGroupOpen),
            ("nothing", CleanupModel(phase: .review(nothing))), ("moving", CleanupModel(phase: .moving(scan))),
            ("finished", CleanupModel(phase: .finished(report(scan, failure: nil)))),
            ("failed", CleanupModel(phase: .finished(report(scan, failure: long)))),
        ]
        for (name, state) in states {
            let problems = try overflow("cleanup-\(name)", AppModel(cleanup: state), setup)
            #expect(problems.isEmpty, "\(name) in \(setup.name): \(problems)")
        }
    }

    @Test func ticksFollowTheRules() throws {
        let scan = try sampleCleanup()
        let demo = try #require(scan.items.first { $0.kind == .appCache })
        let old = try #require(scan.items.first { $0.kind == .oldDownload })

        let closed = CleanupModel(phase: .review(scan))
        #expect(closed.isTicked(demo))
        #expect(!closed.selection.contains { $0.kind.needsDecision })
        closed.highlighted = .item(old.id)
        #expect(closed.toggleHighlighted())
        #expect(closed.isTicked(old))
        closed.highlighted = .group(.log)
        #expect(closed.toggleHighlighted())
        #expect(!closed.selection.contains { $0.kind == .log })

        let open = CleanupModel(phase: .review(scan), openApps: Set(demo.owners.map(\.id)))
        #expect(!open.isTicked(demo))
        open.setTicked(true, demo)
        #expect(!open.isTicked(demo))
    }
}
#endif
