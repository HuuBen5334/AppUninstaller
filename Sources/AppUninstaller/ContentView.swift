import AppKit
import SwiftUI
import UninstallerCore

struct ContentView: View {
    @Bindable var model: AppModel

    var body: some View {
        NavigationSplitView {
            AppListView(model: model)
                .navigationSplitViewColumnWidth(min: Size.sidebar.min, ideal: Size.sidebar.ideal, max: Size.sidebar.max)
        } detail: {
            DetailView(model: model)
        }
        .task {
            await model.checkFullDiskAccess()
            await model.load()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            model.cleanup.refreshOpenApps()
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

    private func confirmation(for scan: ScanResult) -> String {
        let summary = scan.selection(model.ticked).summary + " will move to the Trash."
        return RunningApp.isOpen(scan.app) ? "\(scan.app.name) is open and will quit first. \(summary)" : summary
    }
}
