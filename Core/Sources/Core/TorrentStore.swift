import Foundation
import Observation

public enum DisplayStatus: Equatable, Sendable {
    case fetchingMetadata
    case chooseFiles
    case checking
    case downloading
    case finished
    case seeding
    case paused
    case error(String)
}

public struct TorrentItem: Identifiable, Equatable, Sendable {
    public let id: TorrentID
    public var name: String
    public var files: [FileEntry]?
    public var selection: FileSelection?
    public var engineStatus: EngineStatus?

    public var progress: Double {
        guard selection != nil else { return 0 }

        return engineStatus?.progress ?? 0
    }

    public var downloadRate: Int {
        status == .paused ? 0 : engineStatus?.downloadRate ?? 0
    }

    public var uploadRate: Int {
        status == .paused ? 0 : engineStatus?.uploadRate ?? 0
    }

    public var status: DisplayStatus {
        if let error = engineStatus?.error { return .error(error) }
        guard files != nil else { return .fetchingMetadata }
        guard selection != nil else { return .chooseFiles }
        guard let engineStatus else { return .checking }
        if engineStatus.isPaused { return .paused }

        switch engineStatus.state {
        case .checking: return .checking
        case .downloadingMetadata: return .fetchingMetadata
        case .downloading: return .downloading
        case .finished: return .finished
        case .seeding: return .seeding
        }
    }
}

@MainActor
@Observable
public final class TorrentStore {
    public private(set) var torrents: [TorrentItem] = []
    public private(set) var errors: [String] = []
    public private(set) var awaitingPicker: [TorrentID] = []

    public var isDownloading: Bool {
        torrents.contains { $0.status == .downloading }
    }

    private let engine: TorrentEngine
    private let trasher: FileTrasher
    private let notifier: TorrentNotifier
    private var ratioStopped: Set<TorrentID> = []

    public init(engine: TorrentEngine, trasher: FileTrasher, notifier: TorrentNotifier) {
        self.engine = engine
        self.trasher = trasher
        self.notifier = notifier
    }

    public func run() async {
        for await event in engine.events {
            handle(event)
        }
    }

    public func add(_ source: TorrentSource, savePath: URL) throws {
        let added = try engine.add(source, savePath: savePath)

        guard !torrents.contains(where: { $0.id == added.id }) else { return }
        torrents.append(TorrentItem(id: added.id, name: added.name))
    }

    public func open(_ urls: [URL], savePath: URL) {
        for url in urls {
            guard let source = TorrentSource(url: url) else {
                errors.append("\(url.lastPathComponent) is not a torrent file or magnet link.")
                continue
            }

            open(source, savePath: savePath)
        }
    }

    public func open(_ source: TorrentSource, savePath: URL) {
        do {
            try add(source, savePath: savePath)
        } catch {
            errors.append(error.localizedDescription)
        }
    }

    public func nextTorrentAwaitingPicker() -> TorrentItem? {
        guard let id = awaitingPicker.first else { return nil }

        awaitingPicker.removeFirst()
        return torrents.first { $0.id == id && $0.status == .chooseFiles }
    }

    public func confirm(_ selection: FileSelection, for id: TorrentID) {
        guard selection.canConfirm, let index = torrents.firstIndex(where: { $0.id == id }) else { return }

        let isFirstSelection = torrents[index].selection == nil
        torrents[index].selection = selection
        engine.setPriorities(selection.priorities, for: id)

        if isFirstSelection {
            engine.resume(id)
        }
    }

    public func saveState() async {
        await engine.saveState()
    }

    public func report(_ error: Error) {
        errors.append(error.localizedDescription)
    }

    public func dismissErrors() {
        errors = []
    }

    public func remove(_ id: TorrentID, trashingFiles: Bool) async {
        guard let item = torrents.first(where: { $0.id == id }) else { return }

        torrents.removeAll { $0.id == id }
        awaitingPicker.removeAll { $0 == id }
        guard let removed = await engine.remove(id), trashingFiles else { return }

        let targets: [URL]
        do {
            targets = try TrashTargets.urls(
                filePaths: removed.filePaths,
                savePath: removed.savePath,
                partFileName: removed.partFileName,
                filesInFolder: trasher.files(in:)
            )
        } catch {
            errors.append("\(item.name): files were not moved to the Trash: \(error.localizedDescription)")
            return
        }

        for url in targets {
            do {
                try trasher.trash(url)
            } catch {
                errors.append("\(url.lastPathComponent): \(error.localizedDescription)")
            }
        }
    }

    public func pause(_ id: TorrentID) {
        engine.pause(id)
    }

    public func resume(_ id: TorrentID) {
        guard torrents.first(where: { $0.id == id })?.selection != nil else { return }

        engine.resume(id)
    }

    public func handle(_ event: EngineEvent) {
        switch event {
        case let .metadataReceived(id, name, files):
            update(id) {
                $0.name = name
                $0.files = files
            }
            if torrents.contains(where: { $0.id == id && $0.status == .chooseFiles }) {
                awaitingPicker.append(id)
                notifier.filesReady(named: name)
            }

        case let .statusesUpdated(statuses):
            for status in statuses {
                apply(status)
            }

        case let .restored(id, name, files, wanted):
            guard !torrents.contains(where: { $0.id == id }) else { return }
            var item = TorrentItem(id: id, name: name, files: files)
            if let files, !wanted.isEmpty {
                item.selection = FileSelection(files: files, selected: wanted)
            }
            torrents.append(item)

        case let .failed(id, message):
            let name = torrents.first { $0.id == id }?.name ?? id.rawValue
            errors.append("\(name): \(message)")

        case let .restoreFailed(message):
            errors.append(message)
        }
    }

    private func apply(_ status: EngineStatus) {
        guard let index = torrents.firstIndex(where: { $0.id == status.id }) else { return }

        let previous = torrents[index].engineStatus
        torrents[index].engineStatus = status

        if previous?.state == .downloading, status.state == .finished || status.state == .seeding {
            notifier.torrentFinished(named: torrents[index].name)
        }

        if SeedingPolicy.ratioReached(status), !ratioStopped.contains(status.id) {
            ratioStopped.insert(status.id)
            engine.pause(status.id)
        }
    }

    private func update(_ id: TorrentID, _ change: (inout TorrentItem) -> Void) {
        guard let index = torrents.firstIndex(where: { $0.id == id }) else { return }

        change(&torrents[index])
    }
}
