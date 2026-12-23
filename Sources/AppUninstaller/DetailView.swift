import SwiftUI
import UninstallerCore

struct DetailView: View {
    @Environment(\.textScale) private var textScale
    let model: AppModel

    var body: some View {
        GeometryReader { proxy in
            VStack(spacing: 0) {
                screen(isCompact: proxy.size.width < Size.compactWidth * textScale)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                if model.lacksFullDiskAccess || !unreadable.isEmpty {
                    AccessStatus(lacksFullDiskAccess: model.lacksFullDiskAccess, unreadable: unreadable)
                }
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
        }
    }

    private var unreadable: [URL] { model.scan?.unreadable ?? [] }

    @ViewBuilder
    private func screen(isCompact: Bool) -> some View {
        switch model.detail {
        case .empty:
            StatusMessage(text: "Select an app to see its files.")
        case .scanning(let app):
            StatusMessage(text: "Scanning \(app.name)", isBusy: true)
        case .unavailable(let app):
            StatusMessage(text: "macOS protects \(app.name), so it can't be removed.")
        case .review(let scan), .quitting(let scan), .moving(let scan):
            ReviewView(model: model, scan: scan, isCompact: isCompact)
        case .finished(let report):
            ReportView(report: report, isCompact: isCompact, dismiss: model.dismissReport)
        }
    }
}
