import Core
import Foundation
import OSLog
import UserNotifications

struct TrashCan: FileTrasher {
    func trash(_ url: URL) throws {
        guard FileManager.default.fileExists(atPath: url.path) else { return }

        try FileManager.default.trashItem(at: url, resultingItemURL: nil)
    }
}

struct CompletionNotifier: TorrentNotifier {
    func requestAuthorization() async throws {
        try await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])
    }

    func torrentFinished(named name: String) {
        post(title: "Download finished", body: name)
    }

    func filesReady(named name: String) {
        post(title: "Choose files to download", body: name)
    }

    private func post(title: String, body: String) {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default

        let request = UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil)
        UNUserNotificationCenter.current().add(request) { error in
            if let error {
                Logger().error("Notification \"\(title)\" was not shown; the torrent list still shows its state: \(error.localizedDescription)")
            }
        }
    }
}

@MainActor
final class SleepGuard {
    private var activity: NSObjectProtocol?

    func update(isDownloading: Bool) {
        if isDownloading, activity == nil {
            activity = ProcessInfo.processInfo.beginActivity(options: .idleSystemSleepDisabled, reason: "Downloading torrents")
        } else if !isDownloading, let activity {
            ProcessInfo.processInfo.endActivity(activity)
            self.activity = nil
        }
    }
}
