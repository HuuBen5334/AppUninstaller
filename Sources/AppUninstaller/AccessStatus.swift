import AppKit
import SwiftUI

struct AccessStatus: View {
    let lacksFullDiskAccess: Bool
    let unreadable: [URL]

    var body: some View {
        HStack(spacing: Space.s) {
            Text(message)
                .text(.meta, Ink.muted)
                .lineLimit(2)
            Button("Open Settings", action: openSettings)
                .buttonStyle(.link)
                .text(.meta, Ink.accent)
                .accessibilityHint("Opens Full Disk Access in System Settings")
            Spacer(minLength: 0)
        }
        .padding(.horizontal, Space.l)
        .padding(.vertical, Space.s)
        .help(unreadable.map(\.path).joined(separator: "\n"))
    }

    private var message: String {
        lacksFullDiskAccess
            ? "Full Disk Access is off. Some leftovers may be missing."
            : "\(unreadable.count) \(unreadable.count == 1 ? "folder" : "folders") couldn't be read. Some leftovers may be missing."
    }

    private func openSettings() {
        guard let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles") else { return }
        NSWorkspace.shared.open(url)
    }
}
