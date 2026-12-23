import AppKit
import UninstallerCore

enum RunningApp {
    static func isOpen(_ app: InstalledApp) -> Bool {
        !instances(of: app).isEmpty
    }

    /// Safe to call from any thread.
    static func isOpen(_ owner: FileOwner) -> Bool {
        if let id = owner.bundleID {
            return NSRunningApplication.runningApplications(withBundleIdentifier: id).contains { !$0.isTerminated }
        }
        return NSWorkspace.shared.runningApplications.contains { $0.bundleURL?.path == owner.path }
    }

    /// Asks the app to quit and waits up to ten seconds. Returns false if it is still open.
    @MainActor
    static func quit(_ app: InstalledApp) async -> Bool {
        instances(of: app).forEach { $0.terminate() }
        let deadline = ContinuousClock.now + .seconds(10)
        while isOpen(app) {
            guard ContinuousClock.now < deadline else { return false }
            try? await Task.sleep(for: .milliseconds(200))
        }
        return true
    }

    private static func instances(of app: InstalledApp) -> [NSRunningApplication] {
        let candidates = app.bundleID.map(NSRunningApplication.runningApplications(withBundleIdentifier:))
            ?? NSWorkspace.shared.runningApplications
        let path = app.url.resolvingSymlinksInPath().path
        return candidates.filter { candidate in
            guard !candidate.isTerminated, let running = candidate.bundleURL?.resolvingSymlinksInPath().path else { return false }
            return running == path || (app.bundleID != nil && running.hasPrefix(path + "/"))
        }
    }
}
