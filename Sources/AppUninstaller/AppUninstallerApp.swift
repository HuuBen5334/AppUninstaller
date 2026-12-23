import SwiftUI

@main
struct AppUninstallerApp: App {
    @State private var model = AppModel()

    var body: some Scene {
        Window("App Uninstaller", id: "main") {
            ContentView(model: model)
                .frame(minWidth: Size.minimumWindow.width, minHeight: Size.minimumWindow.height)
        }
        .defaultSize(Size.window)
        .commands {
            CommandGroup(after: .newItem) {
                Button("Show in Finder", action: model.showHighlightedInFinder)
                    .keyboardShortcut("r", modifiers: [.command, .shift])
                    .disabled(model.highlightedURL == nil)
            }
        }
    }
}
