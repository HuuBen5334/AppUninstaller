import SwiftUI
import UninstallerCore

struct DetailView: View {
    let model: AppModel

    var body: some View {
        switch model.detail {
        case .empty:
            ContentUnavailableView(
                "Select an app",
                systemImage: "app.dashed",
                description: Text("Its size and leftover files will show here.")
            )
        case .scanning(let app):
            ProgressView("Scanning \(app.name)…")
        case .unavailable(let app):
            ContentUnavailableView(
                "\(app.name) can't be removed",
                systemImage: "lock",
                description: Text("macOS protects this app.")
            )
        case .review(let scan):
            ReviewView(model: model, scan: scan)
        case .quitting(let app):
            ProgressView("Quitting \(app.name)…")
        case .moving(let app):
            VStack(spacing: 8) {
                ProgressView("Moving \(app.name) to the Trash…")
                Text("macOS may ask for your password.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
        case .finished(let report):
            ReportView(report: report, dismiss: model.dismissReport)
        }
    }
}
