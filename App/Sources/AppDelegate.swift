import AppKit
import Core
import Observation
import OSLog

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let store: TorrentStore
    var showMainWindow: (() -> Void)?

    private let notifier = CompletionNotifier()
    private let sleepGuard = SleepGuard()

    override init() {
        let support = URL.applicationSupportDirectory.appending(path: "TorrentDock", directoryHint: .isDirectory)
        store = TorrentStore(engine: LibtorrentEngine(stateDirectory: support), trasher: TrashCan(), notifier: notifier)
        super.init()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        Task { await store.run() }
        Task { [store, sleepGuard] in
            for await isDownloading in Observations({ store.isDownloading }) {
                sleepGuard.update(isDownloading: isDownloading)
            }
        }
        Task { [notifier] in
            do {
                if try await !notifier.requestAuthorization() {
                    Logger().error("Notifications are turned off for TorrentDock in System Settings, completion alerts will not show")
                }
            } catch {
                Logger().error("Notification permission request failed, completion alerts will not show: \(error.localizedDescription)")
            }
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        store.open(urls, savePath: DownloadFolder.url)

        showMainWindow?()
        application.activate()
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        Task {
            await store.saveState()
            sender.reply(toApplicationShouldTerminate: true)
        }
        return .terminateLater
    }
}
