import AppKit
import SwiftUI
import UninstallerCore

struct ContentView: View {
    @Bindable var model: AppModel

    var body: some View {
        NavigationSplitView {
            AppListView(model: model)
                .navigationSplitViewColumnWidth(min: 220, ideal: 260, max: 360)
        } detail: {
            VStack(spacing: 0) {
                if model.lacksFullDiskAccess || !unreadable.isEmpty {
                    AccessBanner(lacksFullDiskAccess: model.lacksFullDiskAccess, unreadable: unreadable)
                }
                DetailView(model: model)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .task {
            await model.checkFullDiskAccess()
            await model.load()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            Task { await model.checkFullDiskAccess() }
        }
        .confirmationDialog(
            "Move \(model.review?.app.name ?? "app") to the Trash?",
            isPresented: $model.isConfirming,
            titleVisibility: .visible,
            presenting: model.review
        ) { scan in
            Button("Move to Trash", role: .destructive) { model.remove(scan) }
            Button("Cancel", role: .cancel) {}
        } message: { scan in
            Text(confirmation(for: scan))
        }
        .alert("\(model.appThatStayedOpen) is still open", isPresented: $model.isShowingQuitFailure) {
            Button("OK") {}
        } message: {
            Text("Nothing was removed. Quit the app, then try again.")
        }
    }

    private var unreadable: [URL] { model.review?.unreadable ?? [] }

    private func confirmation(for scan: ScanResult) -> String {
        let summary = scan.selection(model.ticked).summary + " will be moved."
        return RunningApp.isOpen(scan.app) ? "\(scan.app.name) is open and will quit first. \(summary)" : summary
    }
}
