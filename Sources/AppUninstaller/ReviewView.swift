import SwiftUI
import UninstallerCore

/// Stays on screen from review through removal, so nothing jumps while files move.
struct ReviewView: View {
    @Bindable var model: AppModel
    let scan: ScanResult
    let isCompact: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
                .padding(Space.l)
            files
                .disabled(model.isRemoving)
                .opacity(model.isRemoving ? .dimmed : 1)
        }
    }

    private var header: some View {
        let layout = isCompact
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Space.m))
            : AnyLayout(HStackLayout(spacing: Space.m))
        return layout {
            HStack(spacing: Space.m) {
                AppIcon(path: scan.app.url.path, size: Size.headerIcon)
                VStack(alignment: .leading, spacing: Space.xs) {
                    Text(scan.app.name)
                        .text(.focal)
                        .lineLimit(2)
                        .accessibilityAddTraits(.isHeader)
                    Text(scan.selection(model.ticked).summary)
                        .text(.figure)
                        .monospacedDigit()
                    if let version = scan.app.version {
                        Text("Version \(version)")
                            .text(.meta, Ink.muted)
                            .lineLimit(1)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            action
        }
    }

    @ViewBuilder
    private var action: some View {
        if let step = model.removalStep {
            HStack(spacing: Space.s) {
                ProgressView().controlSize(.small)
                Text(step).text(.figure)
            }
            .accessibilityElement(children: .combine)
        } else {
            Button {
                model.isConfirming = true
            } label: {
                Text("Move to Trash…").text(.heading, Ink.fromControl)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
        }
    }

    private var files: some View {
        let certain = scan.leftovers.filter(\.isPreselected)
        let uncertain = scan.leftovers.filter { !$0.isPreselected }
        return List(selection: $model.highlighted) {
            if !uncertain.isEmpty {
                Section {
                    rows(uncertain)
                } header: {
                    SectionTitle(title: "Check first", summary: uncertain.summary)
                }
            }
            Section {
                rows([scan.application] + certain)
            } header: {
                SectionTitle(title: "Matched to this app", summary: ([scan.application] + certain).summary)
            }
            if scan.leftovers.isEmpty {
                Text("No leftover files found.").text(.meta, Ink.muted)
            }
        }
        .listStyle(.inset)
        .onKeyPress(.space, phases: .down) { _ in model.toggleHighlighted() ? .handled : .ignored }
    }

    private func rows(_ items: [FoundItem]) -> some View {
        ForEach(items) { item in
            FileRow(file: item.rowContent, isCompact: isCompact) {
                Toggle(isOn: Binding(get: { model.isTicked(item) }, set: { model.setTicked($0, item) })) {
                    Text(item.spokenLabel)
                }
                .toggleStyle(.checkbox)
                .labelsHidden()
                .disabled(item.reason == .application)
                .help(item.reason == .application ? "The app is always included" : "Move this file to the Trash")
            }
            .listRowSeparator(.hidden)
        }
    }
}

struct SectionTitle: View {
    let title: String
    let summary: String

    var body: some View {
        HStack(spacing: Space.s) {
            Text(title)
                .text(.heading)
                .lineLimit(1)
            Spacer(minLength: Space.s)
            Text(summary)
                .text(.meta, Ink.muted)
                .monospacedDigit()
                .lineLimit(1)
        }
    }
}
