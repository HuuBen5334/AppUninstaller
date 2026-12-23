import AppKit
import SwiftUI
import UninstallerCore

struct ItemRow: View {
    let item: FoundItem
    @Binding var isTicked: Bool

    var body: some View {
        HStack(spacing: 12) {
            Toggle(isOn: $isTicked) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.url.lastPathComponent)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Text(item.url.abbreviatedParent)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Text(details)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    if let sharing {
                        Label(sharing, systemImage: "exclamationmark.triangle")
                            .font(.caption)
                            .foregroundStyle(.orange)
                    }
                }
                .padding(.leading, 4)
            }
            .toggleStyle(.checkbox)
            .disabled(item.reason == .application)
            .accessibilityLabel(spokenLabel)
            .help(item.url.path)

            Spacer(minLength: 8)

            Text(item.size.fileSize)
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)

            Button {
                NSWorkspace.shared.activateFileViewerSelecting([item.url])
            } label: {
                Image(systemName: "magnifyingglass")
            }
            .buttonStyle(.borderless)
            .help("Show in Finder")
            .accessibilityLabel("Show \(item.url.lastPathComponent) in Finder")
        }
        .padding(.vertical, 4)
    }

    private var details: String {
        item.reason == .application
            ? "Always included"
            : "\(item.category.rawValue) · \(item.reason.explanation)"
    }

    private var sharing: String? {
        item.sharedWith.isEmpty ? nil : "May also belong to \(item.sharedWith.formatted(.list(type: .and)))"
    }

    private var spokenLabel: String {
        [item.url.lastPathComponent, item.url.abbreviatedParent, details, sharing, item.size.fileSize]
            .compactMap { $0 }
            .joined(separator: ", ")
    }
}
