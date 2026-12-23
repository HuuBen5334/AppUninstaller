import SwiftUI
import UninstallerCore

struct ReportView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var showsMoved = false
    @AccessibilityFocusState private var isTitleFocused: Bool

    let report: ReportContent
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
                        SectionTitle(title: "Not moved", summary: report.failed.map(\.file).summary)
                    }
                }
                if !report.moved.isEmpty {
                    Section {
                        if showsMoved { rows(report.moved) }
                    } header: {
                        movedTitle
                    }
                }
            }
            .listStyle(.inset)
        }
        .onAppear {
            isTitleFocused = true
            AccessibilityNotification.Announcement([report.title, report.detail].compactMap { $0 }.joined(separator: ". ")).post()
        }
    }

    private var header: some View {
        let layout = isCompact
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Space.m))
            : AnyLayout(HStackLayout(alignment: .top, spacing: Space.m))
        return layout {
            VStack(alignment: .leading, spacing: Space.xs) {
                Text(report.title)
                    .text(.focal)
                    .lineLimit(3)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityFocused($isTitleFocused)
                if let detail = report.detail {
                    Text(detail).text(.figure)
                }
                if let note = report.note {
                    Text(note).text(.body, Ink.muted)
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
                SectionTitle(title: "Moved to Trash", summary: report.moved.map(\.file).summary)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityValue(showsMoved ? "Expanded" : "Collapsed")
    }

    private func rows(_ entries: [ReportContent.Entry]) -> some View {
        ForEach(entries) { entry in
            FileRow(file: entry.file, isCompact: isCompact, failure: entry.failure, canShowInFinder: entry.failure != nil) { EmptyView() }
                .listRowSeparator(.hidden)
        }
    }
}
