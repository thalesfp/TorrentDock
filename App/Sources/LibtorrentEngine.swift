import Core
import Engine
import Foundation

@MainActor
final class LibtorrentEngine: NSObject, TorrentEngine {
    let events: AsyncStream<EngineEvent>

    private let continuation: AsyncStream<EngineEvent>.Continuation
    private let session: TDSession

    init(stateDirectory: URL) {
        (events, continuation) = AsyncStream.makeStream()
        session = TDSession(stateDirectory: stateDirectory.path)
        super.init()
        session.delegate = self
        session.restoreTorrents()
    }

    func add(_ source: TorrentSource, savePath: URL) throws -> AddedTorrent {
        let added = switch source {
        case let .magnet(uri): try session.addMagnet(uri, savePath: savePath.path)
        case let .file(url): try session.addTorrentFile(url.path, savePath: savePath.path)
        }

        return AddedTorrent(id: TorrentID(added.infoHash), name: added.name)
    }

    func setPriorities(_ priorities: [FilePriority], for id: TorrentID) {
        let wanted = priorities.map { NSNumber(value: $0 == .normal) }

        session.setWantedFiles(wanted, forTorrent: id.rawValue)
    }

    func resume(_ id: TorrentID) {
        session.resumeTorrent(id.rawValue)
    }

    func pause(_ id: TorrentID) {
        session.pauseTorrent(id.rawValue)
    }

    func remove(_ id: TorrentID) async -> RemovedTorrent? {
        let (savePath, partFileName, filePaths) = await session.removeTorrent(id.rawValue)
        guard let savePath, let partFileName, let filePaths else { return nil }

        return RemovedTorrent(savePath: URL(fileURLWithPath: savePath, isDirectory: true), partFileName: partFileName, filePaths: filePaths)
    }

    func saveState() async {
        await session.saveState()
    }
}

extension LibtorrentEngine: TDSessionDelegate {
    nonisolated func session(_ session: TDSession, didReceiveMetadataForTorrent infoHash: String, name: String, files: [TDFile]) {
        let entries = files.map { FileEntry(index: $0.index, path: $0.path, size: $0.size) }

        continuation.yield(.metadataReceived(TorrentID(infoHash), name: name, files: entries))
    }

    nonisolated func session(_ session: TDSession, didRestoreTorrent infoHash: String, name: String, files: [TDFile]?, wantedIndexes wanted: IndexSet) {
        let entries = files?.map { FileEntry(index: $0.index, path: $0.path, size: $0.size) }

        continuation.yield(.restored(TorrentID(infoHash), name: name, files: entries, wanted: Set(wanted)))
    }

    nonisolated func session(_ session: TDSession, didFailToRestoreFile path: String, message: String) {
        continuation.yield(.restoreFailed(message: "\((path as NSString).lastPathComponent): \(message)"))
    }

    nonisolated func session(_ session: TDSession, didUpdateStatuses statuses: [TDStatus]) {
        let converted = statuses.map {
            EngineStatus(
                id: TorrentID($0.infoHash),
                state: Self.state($0.state),
                isPaused: $0.paused,
                progress: $0.progress,
                downloadRate: $0.downloadRate,
                uploadRate: $0.uploadRate,
                uploaded: $0.uploaded,
                downloaded: $0.downloaded,
                wantedDone: $0.wantedDone,
                error: $0.errorMessage
            )
        }

        continuation.yield(.statusesUpdated(converted))
    }

    nonisolated func session(_ session: TDSession, torrent infoHash: String, didFailWithMessage message: String) {
        continuation.yield(.failed(TorrentID(infoHash), message: message))
    }

    private nonisolated static func state(_ state: TDTorrentState) -> EngineState {
        switch state {
        case .checking: .checking
        case .downloadingMetadata: .downloadingMetadata
        case .downloading: .downloading
        case .finished: .finished
        case .seeding: .seeding
        @unknown default: .checking
        }
    }
}
