import AppKit

@MainActor
enum Finder {
    static func show(_ url: URL) {
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }
}
