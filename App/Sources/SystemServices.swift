import Core
import Foundation
import OSLog
import UserNotifications

struct TrashCan: FileTrasher {
    func trash(_ url: URL) throws {
        guard FileManager.default.fileExists(atPath: url.path) else { return }

        try FileManager.default.trashItem(at: url, resultingItemURL: nil)
    }

    func files(in folder: URL) throws -> [String] {
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: folder.path, isDirectory: &isDirectory), isDirectory.boolValue else { return [] }

        let base = folder.standardizedFileURL.path + "/"
        var failure: Error?
        guard let enumerator = FileManager.default.enumerator(at: folder, includingPropertiesForKeys: [.isDirectoryKey], errorHandler: { _, error in
            failure = error
            return false
        }) else {
            throw CocoaError(.fileReadUnknown, userInfo: [NSFilePathErrorKey: folder.path])
        }

        var files: [String] = []
        for case let url as URL in enumerator {
            if try url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory != true {
                files.append(String(url.standardizedFileURL.path.dropFirst(base.count)))
            }
        }
        if let failure { throw failure }

        return files
    }
}

final class CompletionNotifier: NSObject, TorrentNotifier, UNUserNotificationCenterDelegate {
    private nonisolated static let finishedCategory = "finished"

    func requestAuthorization() async throws -> Bool {
        UNUserNotificationCenter.current().delegate = self
        return try await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])
    }

    func torrentFinished(named name: String) {
        post(title: "Download finished", body: name, category: Self.finishedCategory)
    }

    func filesReady(named name: String) {
        post(title: "Choose files to download", body: name, category: "")
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        notification.request.content.categoryIdentifier == Self.finishedCategory ? [.banner, .list, .sound] : []
    }

    private func post(title: String, body: String, category: String) {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        content.categoryIdentifier = category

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
