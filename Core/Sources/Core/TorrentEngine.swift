import Foundation

public struct TorrentID: Hashable, Sendable {
    public let rawValue: String

    public init(_ rawValue: String) {
        self.rawValue = rawValue
    }
}

public enum TorrentSource: Equatable, Sendable {
    case magnet(String)
    case file(URL)

    public init?(url: URL) {
        if url.scheme?.lowercased() == "magnet" {
            self = .magnet(url.absoluteString)
        } else if url.isFileURL, url.pathExtension.lowercased() == "torrent" {
            self = .file(url)
        } else {
            return nil
        }
    }
}

public struct RemovedTorrent: Equatable, Sendable {
    public let savePath: URL
    public let partFileName: String
    public let filePaths: [String]

    public init(savePath: URL, partFileName: String, filePaths: [String]) {
        self.savePath = savePath
        self.partFileName = partFileName
        self.filePaths = filePaths
    }
}

public struct AddedTorrent: Equatable, Sendable {
    public let id: TorrentID
    public let name: String

    public init(id: TorrentID, name: String) {
        self.id = id
        self.name = name
    }
}

public enum EngineState: Equatable, Sendable {
    case checking
    case downloadingMetadata
    case downloading
    case finished
    case seeding
}

public struct EngineStatus: Equatable, Sendable {
    public let id: TorrentID
    public let state: EngineState
    public let isPaused: Bool
    public let progress: Double
    public let downloadRate: Int
    public let uploadRate: Int
    public let uploaded: Int64
    public let downloaded: Int64
    public let wantedDone: Int64
    public let error: String?

    public init(
        id: TorrentID,
        state: EngineState,
        isPaused: Bool,
        progress: Double,
        downloadRate: Int,
        uploadRate: Int,
        uploaded: Int64,
        downloaded: Int64,
        wantedDone: Int64,
        error: String? = nil
    ) {
        self.id = id
        self.state = state
        self.isPaused = isPaused
        self.progress = progress
        self.downloadRate = downloadRate
        self.uploadRate = uploadRate
        self.uploaded = uploaded
        self.downloaded = downloaded
        self.wantedDone = wantedDone
        self.error = error
    }
}

public enum EngineEvent: Equatable, Sendable {
    case metadataReceived(TorrentID, name: String, files: [FileEntry])
    case statusesUpdated([EngineStatus])
    case restored(TorrentID, name: String, files: [FileEntry]?, wanted: Set<Int>)
    case failed(TorrentID, message: String)
    case restoreFailed(message: String)
}

@MainActor
public protocol TorrentEngine: AnyObject {
    var events: AsyncStream<EngineEvent> { get }

    func add(_ source: TorrentSource, savePath: URL) throws -> AddedTorrent
    func setPriorities(_ priorities: [FilePriority], for id: TorrentID)
    func resume(_ id: TorrentID)
    func pause(_ id: TorrentID)
    func remove(_ id: TorrentID) async -> RemovedTorrent?
    func saveState() async
}

@MainActor
public protocol FileTrasher {
    func trash(_ url: URL) throws
    func files(in folder: URL) throws -> [String]
}

@MainActor
public protocol TorrentNotifier {
    func torrentFinished(named name: String)
    func filesReady(named name: String)
}
