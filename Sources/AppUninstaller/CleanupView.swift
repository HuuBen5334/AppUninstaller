import SwiftUI
import UninstallerCore

struct CleanupView: View {
    let model: CleanupModel
    let isCompact: Bool
    let dismiss: @MainActor () -> Void

    var body: some View {
        switch model.phase {
        case .idle:
            StatusMessage(text: "Not scanned yet.")
        case .scanning(let folder):
            StatusMessage(text: "Scanning \(folder?.scanLabel ?? "your home folder")", isBusy: true)
        case .review(let scan), .moving(let scan):
            CleanupReviewView(model: model, scan: scan, isCompact: isCompact)
        case .finished(let report):
            ReportView(report: ReportContent(report), isCompact: isCompact, dismiss: dismiss)
        }
    }
}

/// Stays on screen from review through removal, so nothing jumps while files move.
private struct CleanupReviewView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.layoutDirection) private var direction
    @Bindable var model: CleanupModel
    let scan: CleanupScan
    let isCompact: Bool

    var body: some View {
        let selection = model.selection
        VStack(alignment: .leading, spacing: 0) {
            header(selection)
                .padding(Space.l)
            if scan.items.isEmpty {
                Spacer(minLength: 0)
            } else {
                groups
                    .disabled(model.isMoving)
                    .opacity(model.isMoving ? .dimmed : 1)
            }
        }
        .confirmationDialog(
            "Move \(selection.count) \(selection.count == 1 ? "item" : "items") to the Trash?",
            isPresented: $model.isConfirming,
            titleVisibility: .visible
        ) {
            Button("Move to Trash", role: .destructive, action: model.moveTicked)
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("\(selection.totalSize.fileSize) will move. The space is freed when you empty the Trash.")
        }
    }

    private func header(_ selection: [CleanupItem]) -> some View {
        let layout = isCompact
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Space.m))
            : AnyLayout(HStackLayout(alignment: .top, spacing: Space.m))
        return layout {
            VStack(alignment: .leading, spacing: Space.xs) {
                Text(title(selection))
                    .text(.focal)
                    .monospacedDigit()
                    .lineLimit(2)
                    .accessibilityAddTraits(.isHeader)
                if !scan.items.isEmpty {
                    Text("\(selection.count) of \(scan.items.count) items")
                        .text(.figure)
                        .monospacedDigit()
                }
                HStack(spacing: Space.s) {
                    Text("Scanned at \(scan.finishedAt.formatted(date: .omitted, time: .shortened))")
                        .text(.meta, Ink.muted)
                    if !model.isMoving {
                        Button("Scan again", action: model.startScan)
                            .buttonStyle(.link)
                            .text(.meta, Ink.accent)
                    }
                }
                .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            action(selection)
        }
    }

    private func title(_ selection: [CleanupItem]) -> String {
        if scan.items.isEmpty { return "Nothing to clean up" }
        return selection.isEmpty ? "Nothing ticked" : "\(selection.totalSize.fileSize) ticked"
    }

    @ViewBuilder
    private func action(_ selection: [CleanupItem]) -> some View {
        if model.isMoving {
            HStack(spacing: Space.s) {
                ProgressView().controlSize(.small)
                Text("Moving \(selection.count) \(selection.count == 1 ? "item" : "items")").text(.figure)
            }
            .accessibilityElement(children: .combine)
        } else if !scan.items.isEmpty {
            Button(action: model.confirm) {
                Text("Move to Trash…").text(.heading, Ink.fromControl)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .disabled(selection.isEmpty)
        }
    }

    private var groups: some View {
        let items = Dictionary(grouping: scan.items, by: \.kind)
        return List(selection: $model.highlighted) {
            ForEach(CleanupKind.allCases.filter { items[$0] != nil }, id: \.self) { kind in
                let members = items[kind] ?? []
                let isOpen = model.openGroups.contains(kind)
                groupRow(kind, members, isOpen: isOpen)
                    .tag(CleanupModel.Row.group(kind))
                    .listRowSeparator(.hidden)
                if isOpen {
                    ForEach(members) { item in
                        row(item)
                            .tag(CleanupModel.Row.item(item.id))
                            .listRowSeparator(.hidden)
                    }
                }
            }
        }
        .listStyle(.inset)
        .onKeyPress(.space, phases: .down) { _ in model.toggleHighlighted() ? .handled : .ignored }
        .onKeyPress(keys: [.leftArrow, .rightArrow], phases: .down) { press in
            let opens = (press.key == .rightArrow) == (direction == .leftToRight)
            return model.setHighlightedGroupOpen(opens) ? .handled : .ignored
        }
    }

    private func groupRow(_ kind: CleanupKind, _ members: [CleanupItem], isOpen: Bool) -> some View {
        let available = members.filter { !model.isInUse($0) }
        // With no sources a toggle counts as on.
        let ticks = available.isEmpty ? [Tick(isOn: .constant(false))] : available.map { Tick(isOn: tick($0)) }
        return HStack(spacing: Space.s) {
            Toggle(sources: ticks, isOn: \.isOn) {
                Text("\(kind.title), \(members.summary)")
            }
            .toggleStyle(.checkbox)
            .labelsHidden()
            .disabled(available.isEmpty)
            SectionTitle(title: kind.title, summary: members.summary)
            Button {
                withAnimation(Motion.reveal(reduced: reduceMotion)) { model.setOpen(!isOpen, kind) }
            } label: {
                Caret(isOpen: isOpen)
            }
            .buttonStyle(.borderless)
            .accessibilityLabel(isOpen ? "Hide files" : "Show files")
            .accessibilityValue(kind.title)
        }
    }

    private func row(_ item: CleanupItem) -> some View {
        let file = item.rowContent(openOwners: model.openOwners(of: item))
        return FileRow(file: file, isCompact: isCompact) {
            Toggle(isOn: tick(item)) { Text(item.spokenLabel(note: file.note)) }
                .toggleStyle(.checkbox)
                .labelsHidden()
                .disabled(model.isInUse(item))
        }
        .padding(.leading, Space.l)
    }

    private func tick(_ item: CleanupItem) -> Binding<Bool> {
        Binding(get: { model.isTicked(item) }, set: { model.setTicked($0, item) })
    }
}

private struct Tick {
    let isOn: Binding<Bool>
}
