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
        for index in 0..<30 {
            let folder = home.appendingPathComponent("Library/Caches/com.acme.Demo.part\(index)")
            try files.createDirectory(at: folder, withIntermediateDirectories: true)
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

    private func overflow(_ detail: AppModel.Detail, size: NSSize) -> [String] {
        let window = NSWindow(contentRect: NSRect(origin: .zero, size: size), styleMask: [.titled, .resizable], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        let host = NSHostingView(rootView: ContentView(model: AppModel(detail: detail)))
        host.sizingOptions = []
        window.contentView = host
        window.setContentSize(size)
        window.orderFrontRegardless()
        RunLoop.main.run(until: Date().addingTimeInterval(0.5))
        host.layoutSubtreeIfNeeded()
        defer { window.close() }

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

    @Test(arguments: [NSSize(width: 720, height: 440), NSSize(width: 900, height: 600)])
    func everyStateFitsTheWindow(size: NSSize) throws {
        let scan = try sampleScan()
        let partlyUnreadable = ScanResult(
            app: scan.app, application: scan.application, leftovers: scan.leftovers,
            unreadable: [URL(fileURLWithPath: "/Library/Caches")]
        )
        let long = String(repeating: "The item could not be moved because access was denied. ", count: 4)
        let states: [(String, AppModel.Detail)] = [
            ("empty", .empty), ("scanning", .scanning(scan.app)), ("unavailable", .unavailable(scan.app)),
            ("review", .review(scan)), ("partly unreadable", .review(partlyUnreadable)), ("quitting", .quitting(scan.app)), ("moving", .moving(scan.app)),
            ("finished", .finished(report(scan, failure: nil))), ("failed", .finished(report(scan, failure: long))),
        ]
        for (name, state) in states {
            let problems = overflow(state, size: size)
            #expect(problems.isEmpty, "\(name) at \(size): \(problems)")
        }
    }
}
#endif
