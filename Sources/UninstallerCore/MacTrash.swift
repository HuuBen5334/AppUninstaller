#if os(macOS)
import Foundation

public struct MacTrash: Trash {
    let canAskForPassword: Bool

    /// With `canAskForPassword`, items that need an administrator password are handed to Finder. Without, they stay in place.
    public init(canAskForPassword: Bool) {
        self.canAskForPassword = canAskForPassword
    }

    public func move(_ items: [RemovableItem]) -> [RemovableItem: RemovalOutcome] {
        moveToTrash(
            items,
            directly: { try FileManager.default.trashItem(at: $0, resultingItemURL: nil) },
            throughFinder: canAskForPassword ? { askFinder(toDelete: $0.map(\.path)) } : nil
        )
    }

    private func askFinder(toDelete paths: [String]) -> String? {
        let script = """
        on run argv
            set targets to {}
            repeat with onePath in argv
                set end of targets to (POSIX file (contents of onePath)) as alias
            end repeat
            with timeout of 600 seconds
                tell application "Finder" to delete targets
            end timeout
        end run
        """
        guard let problem = runTool("/usr/bin/osascript", ["-e", script] + paths) else { return nil }
        if problem.contains("(-128)") { return "The password prompt was cancelled." }
        if problem.contains("(-1743)") {
            return "App Uninstaller isn't allowed to control Finder. Allow it in System Settings, Privacy & Security, Automation."
        }
        return problem
    }
}

/// Stops a background agent so it does not outlive the app it belongs to.
public func unloadLaunchAgent(_ plist: URL) {
    _ = runTool("/bin/launchctl", ["bootout", "gui/\(getuid())", plist.path])
}

/// Returns nil on success, or what the tool printed.
private func runTool(_ path: String, _ arguments: [String]) -> String? {
    let process = Process()
    let errors = Pipe()
    process.executableURL = URL(fileURLWithPath: path)
    process.arguments = arguments
    process.standardOutput = FileHandle.nullDevice
    process.standardError = errors
    do { try process.run() } catch { return error.localizedDescription }
    let output = errors.fileHandleForReading.readDataToEndOfFile()
    process.waitUntilExit()
    guard process.terminationStatus != 0 else { return nil }
    let message = String(decoding: output, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
    return message.isEmpty ? "\(path) exited with status \(process.terminationStatus)" : message
}
#endif
