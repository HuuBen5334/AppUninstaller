#if os(macOS)
import Foundation

/// Uses the normal Trash, and asks Finder for items that need an administrator password.
public struct MacTrash: Trash {
    public init() {}

    public func move(_ items: [RemovableItem]) -> [RemovableItem: RemovalOutcome] {
        var outcomes: [RemovableItem: RemovalOutcome] = [:]
        var refused: [RemovableItem] = []
        for item in items {
            do {
                try FileManager.default.trashItem(at: item.url, resultingItemURL: nil)
                outcomes[item] = .movedToTrash
            } catch {
                refused.append(item)
                outcomes[item] = .failed(error.localizedDescription)
            }
        }
        guard !refused.isEmpty else { return outcomes }

        let problem = askFinder(toDelete: refused.map(\.url.path))
        for item in refused {
            if fileKind(item.url) == nil {
                outcomes[item] = .movedToTrash
            } else if let problem {
                outcomes[item] = .failed(problem)
            }
        }
        return outcomes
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
        return runTool("/usr/bin/osascript", ["-e", script] + paths)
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
