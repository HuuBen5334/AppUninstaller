import SwiftUI
import UninstallerCore

struct ReportView: View {
    let report: UninstallReport
    let dismiss: @MainActor () -> Void

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            List {
                if !report.failed.isEmpty {
                    Section("Not moved") {
                        ForEach(report.failed) { ReportRow(entry: $0) }
                    }
                }
                if !report.removed.isEmpty {
                    Section("Moved to the Trash") {
                        ForEach(report.removed) { ReportRow(entry: $0) }
                    }
                }
            }
            .listStyle(.inset)
            Divider()
            HStack {
                Spacer()
                Button("Back to Apps", action: dismiss)
                    .keyboardShortcut(.defaultAction)
                    .controlSize(.large)
            }
            .padding(16)
        }
    }

    private var header: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: report.failed.isEmpty ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                .font(.largeTitle)
                .foregroundStyle(report.failed.isEmpty ? .green : .orange)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.title2.bold())
                    .accessibilityAddTraits(.isHeader)
                Text(summary)
                    .foregroundStyle(.secondary)
                if report.needsRestart {
                    Text("Restart your Mac to stop background items that may still be running.")
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            Spacer()
        }
        .padding(16)
    }

    private var title: String {
        report.stoppedAtApplication ? "\(report.app.name) was not removed" : "\(report.app.name) was removed"
    }

    private var summary: String {
        if report.stoppedAtApplication {
            return "The app couldn't be moved to the Trash, so its files were left alone."
        }
        let moved = report.removed.map(\.found).summary + " moved to the Trash."
        return report.failed.isEmpty ? moved : moved + " \(report.failed.count) could not be moved."
    }
}

private struct ReportRow: View {
    let entry: UninstallReport.Entry

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(entry.found.url.lastPathComponent)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Text(entry.found.url.abbreviatedParent)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                if case .failed(let reason) = entry.outcome {
                    Text(reason)
                        .font(.caption)
                        .foregroundStyle(.red)
                        .textSelection(.enabled)
                }
            }
            Spacer(minLength: 8)
            Text(entry.found.size.fileSize)
                .monospacedDigit()
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 4)
        .help(entry.found.url.path)
        .accessibilityElement(children: .combine)
    }
}
