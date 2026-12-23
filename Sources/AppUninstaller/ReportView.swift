import SwiftUI
import UninstallerCore

struct ReportView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var showsMoved = false
    @AccessibilityFocusState private var isTitleFocused: Bool

    let report: UninstallReport
    let isCompact: Bool
    let dismiss: @MainActor () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
                .padding(Space.l)
            List {
                if !report.failed.isEmpty {
                    Section {
                        rows(report.failed)
                    } header: {
                        SectionTitle(title: "Not moved", items: report.failed.map(\.found))
                    }
                }
                if !report.removed.isEmpty {
                    Section {
                        if showsMoved { rows(report.removed) }
                    } header: {
                        movedTitle
                    }
                }
            }
            .listStyle(.inset)
        }
        .onAppear {
            isTitleFocused = true
            AccessibilityNotification.Announcement([title, detail].compactMap { $0 }.joined(separator: ". ")).post()
        }
    }

    private var header: some View {
        let layout = isCompact
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Space.m))
            : AnyLayout(HStackLayout(alignment: .top, spacing: Space.m))
        return layout {
            VStack(alignment: .leading, spacing: Space.xs) {
                Text(title)
                    .text(.focal)
                    .lineLimit(3)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityFocused($isTitleFocused)
                if let detail {
                    Text(detail).text(.figure)
                }
                if report.needsRestart {
                    Text("Restart your Mac to stop its background items.").text(.body, Ink.muted)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Button(action: dismiss) {
                Text("Done").text(.heading, Ink.fromControl)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .keyboardShortcut(.defaultAction)
        }
    }

    private var movedTitle: some View {
        Button {
            withAnimation(Motion.reveal(reduced: reduceMotion)) { showsMoved.toggle() }
        } label: {
            HStack(spacing: Space.s) {
                Caret(isOpen: showsMoved)
                SectionTitle(title: "Moved to Trash", items: report.removed.map(\.found))
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityValue(showsMoved ? "Expanded" : "Collapsed")
    }

    private func rows(_ entries: [UninstallReport.Entry]) -> some View {
        ForEach(entries) { entry in
            FileRow(item: entry.found, isCompact: isCompact, failure: entry.failure, canShowInFinder: entry.failure != nil) { EmptyView() }
                .listRowSeparator(.hidden)
        }
    }

    private var title: String {
        report.stoppedAtApplication
            ? "\(report.app.name) was not moved"
            : "\(report.app.name) moved to Trash, \(report.removed.map(\.found).totalSize.fileSize)"
    }

    private var detail: String? {
        if report.stoppedAtApplication { return "Its other files were left in place." }
        guard !report.failed.isEmpty else { return nil }
        return report.failed.count == 1 ? "1 file could not be moved." : "\(report.failed.count) files could not be moved."
    }
}

private extension UninstallReport.Entry {
    var failure: String? {
        if case .failed(let reason) = outcome { reason } else { nil }
    }
}
