import SwiftUI
import UninstallerCore

struct ReviewView: View {
    let model: AppModel
    let scan: ScanResult

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            items
            Divider()
            footer
        }
    }

    private var header: some View {
        HStack(spacing: 12) {
            AppIcon(path: scan.app.url.path, size: 56)
            VStack(alignment: .leading, spacing: 2) {
                Text(scan.app.name)
                    .font(.title2.bold())
                    .lineLimit(1)
                    .accessibilityAddTraits(.isHeader)
                Text("\(([scan.application] + scan.leftovers).totalSize.fileSize) in total")
                    .foregroundStyle(.secondary)
            }
            Spacer()
        }
        .padding(16)
    }

    private var items: some View {
        let certain = scan.leftovers.filter(\.isPreselected)
        let uncertain = scan.leftovers.filter { !$0.isPreselected }
        return List {
            Section("App") {
                ItemRow(item: scan.application, isTicked: .constant(true))
            }
            if !certain.isEmpty {
                Section("Leftover files") { rows(certain) }
            }
            if !uncertain.isEmpty {
                Section("Check before ticking") { rows(uncertain) }
            }
            if scan.leftovers.isEmpty {
                Text("No leftover files found.")
                    .foregroundStyle(.secondary)
            }
        }
        .listStyle(.inset)
    }

    private func rows(_ items: [FoundItem]) -> some View {
        ForEach(items) { item in
            ItemRow(item: item, isTicked: Binding(
                get: { model.ticked.contains(item.id) },
                set: { model.setTicked($0, item) }
            ))
        }
    }

    private var footer: some View {
        HStack {
            Text("\(scan.selection(model.ticked).summary) selected")
                .monospacedDigit()
                .foregroundStyle(.secondary)
            Spacer()
            Button("Move to Trash…") { model.isConfirming = true }
                .controlSize(.large)
        }
        .padding(16)
    }
}
