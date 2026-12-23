import SwiftUI
import UninstallerCore

struct AppListView: View {
    @Bindable var model: AppModel
    @State private var query = ""

    var body: some View {
        let apps = matchingApps
        List(apps, selection: $model.selection) { app in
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
        .disabled(model.isRemoving)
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

    private var matchingApps: [InstalledApp] {
        let text = query.trimmingCharacters(in: .whitespaces)
        return text.isEmpty ? model.apps : model.apps.filter { $0.name.localizedStandardContains(text) }
    }
}
