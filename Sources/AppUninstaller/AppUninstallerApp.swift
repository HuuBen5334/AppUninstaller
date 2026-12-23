import SwiftUI

@main
struct AppUninstallerApp: App {
    @State private var model = AppModel()

    var body: some Scene {
        Window("App Uninstaller", id: "main") {
            ContentView(model: model)
                .frame(minWidth: 720, minHeight: 440)
        }
        .defaultSize(width: 900, height: 600)
    }
}
