import AppKit
import SwiftUI

struct AccessBanner: View {
    let lacksFullDiskAccess: Bool
    let unreadable: [URL]

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "info.circle")
                .accessibilityHidden(true)
            Text(message)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 8)
            Button("Open Settings", action: openSettings)
                .accessibilityHint("Opens Full Disk Access in System Settings")
        }
        .font(.callout)
        .foregroundStyle(.secondary)
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .background(.quaternary.opacity(0.5))
        .help(unreadable.map(\.path).joined(separator: "\n"))
    }

    private var message: String {
        lacksFullDiskAccess
            ? "Some leftovers can't be found without Full Disk Access."
            : "Some folders couldn't be read, so leftovers may be missing."
    }

    private func openSettings() {
        guard let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles") else { return }
        NSWorkspace.shared.open(url)
    }
}
