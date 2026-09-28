import SwiftUI

@main
struct TorrentDockApp: App {
    @NSApplicationDelegateAdaptor private var appDelegate: AppDelegate

    var body: some Scene {
        Window("TorrentDock", id: "main") {
            TorrentListView(store: appDelegate.store, appDelegate: appDelegate)
        }

        Settings {
            SettingsView()
        }
    }
}
