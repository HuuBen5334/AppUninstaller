import SwiftUI
import UninstallerCore

struct AppListView: View {
    @Bindable var model: AppModel
    @State private var query = ""

    var body: some View {
        let apps = matchingApps
        List(apps, selection: $model.selection) { app in
            AppRow(app: app)
        }
        .disabled(model.isRemoving)
        .searchable(text: $query, placement: .sidebar, prompt: "Search apps")
        .overlay {
            if !apps.isEmpty {
                EmptyView()
            } else if !model.apps.isEmpty {
                ContentUnavailableView.search(text: query)
            } else if model.isLoading {
                ProgressView("Finding apps…")
            } else {
                ContentUnavailableView("No apps found", systemImage: "app.dashed")
            }
        }
    }

    private var matchingApps: [InstalledApp] {
        let text = query.trimmingCharacters(in: .whitespaces)
        return text.isEmpty ? model.apps : model.apps.filter { $0.name.localizedStandardContains(text) }
    }
}

private struct AppRow: View {
    let app: InstalledApp

    var body: some View {
        HStack(spacing: 8) {
            AppIcon(path: app.url.path, size: 28)
            VStack(alignment: .leading, spacing: 1) {
                Text(app.name).lineLimit(1)
                if let version = app.version {
                    Text(version)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .accessibilityLabel("Version \(version)")
                }
            }
        }
        .padding(.vertical, 2)
        .help(app.url.path)
        .accessibilityElement(children: .combine)
    }
}
