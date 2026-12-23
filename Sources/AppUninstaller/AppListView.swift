import SwiftUI
import UninstallerCore

struct AppListView: View {
    @Bindable var model: AppModel
    @State private var query = ""

    var body: some View {
        let apps = matchingApps
        List(selection: $model.selection) {
            if !isSearching {
                Text("Clean up")
                    .text(.body)
                    .lineLimit(1)
                    .help("Find caches, temporary files, old logs and old downloads")
                    .tag(AppModel.SidebarItem.cleanup)
            }
            Section {
                ForEach(apps) { app in
                    row(app).tag(AppModel.SidebarItem.app(app.id))
                }
            } header: {
                Text("Apps").text(.meta, Ink.muted)
            }
        }
        .disabled(model.isBusy)
        .searchable(text: $query, placement: .sidebar, prompt: "Search apps")
        .overlay {
            if apps.isEmpty {
                if !model.apps.isEmpty {
                    StatusMessage(text: "No app matches \u{201C}\(query)\u{201D}.")
                } else if model.isLoading {
                    StatusMessage(text: "Finding apps", isBusy: true)
                } else {
                    StatusMessage(text: "No removable apps in your Applications folders.")
                }
            }
        }
    }

    private func row(_ app: InstalledApp) -> some View {
        HStack(spacing: Space.s) {
            AppIcon(path: app.url.path, size: Size.listIcon)
            Text(app.name)
                .text(.body)
                .lineLimit(1)
                .truncationMode(.middle)
        }
        .help(app.url.path)
        .accessibilityElement(children: .combine)
    }

    private var searchText: String { query.trimmingCharacters(in: .whitespaces) }
    private var isSearching: Bool { !searchText.isEmpty }

    private var matchingApps: [InstalledApp] {
        isSearching ? model.apps.filter { $0.name.localizedStandardContains(searchText) } : model.apps
    }
}
