import Core
import Foundation
import Testing

@MainActor
private final class FakeEngine: TorrentEngine {
    struct AddError: Error {}

    let events = AsyncStream<EngineEvent> { _ in }
    var priorities: [TorrentID: [FilePriority]] = [:]
    var resumed: [TorrentID] = []
    var paused: [TorrentID] = []
    var removed: [TorrentID] = []
    var filePathsOnDisk = ["Album/01.flac", "Album/02.flac.part"]
    var failAdd = false

    func add(_ source: TorrentSource, savePath: URL) throws -> AddedTorrent {
        if failAdd { throw AddError() }

        return AddedTorrent(id: TorrentID("abc"), name: "abc")
    }

    func setPriorities(_ priorities: [FilePriority], for id: TorrentID) {
        self.priorities[id] = priorities
    }

    func resume(_ id: TorrentID) {
        resumed.append(id)
    }

    func pause(_ id: TorrentID) {
        paused.append(id)
    }

    func remove(_ id: TorrentID) async -> RemovedTorrent? {
        removed.append(id)
        return RemovedTorrent(savePath: downloads, partFileName: ".abc.parts", filePaths: filePathsOnDisk)
    }

    func saveState() async {}
}

@MainActor
private final class FakeTrasher: FileTrasher {
    struct TrashError: Error {}

    var trashed: [URL] = []
    var folderContents: [String: [String]] = [:]
    var fail = false
    var failListing = false

    func trash(_ url: URL) throws {
        if fail { throw TrashError() }

        trashed.append(url)
    }

    func files(in folder: URL) throws -> [String] {
        if failListing { throw TrashError() }

        return folderContents[folder.lastPathComponent] ?? []
    }
}

@MainActor
private final class FakeNotifier: TorrentNotifier {
    var finished: [String] = []
    var filesReady: [String] = []

    func torrentFinished(named name: String) {
        finished.append(name)
    }

    func filesReady(named name: String) {
        filesReady.append(name)
    }
}

@MainActor
private struct Harness {
    let engine = FakeEngine()
    let trasher = FakeTrasher()
    let notifier = FakeNotifier()
    let store: TorrentStore

    init() {
        store = TorrentStore(engine: engine, trasher: trasher, notifier: notifier)
    }
}

private let id = TorrentID("abc")
private let downloads = URL(fileURLWithPath: "/tmp")
private let files = [
    FileEntry(index: 0, path: "Album/01.flac", size: 10),
    FileEntry(index: 1, path: "Album/02.flac", size: 20),
]

private func status(
    _ state: EngineState,
    paused: Bool = false,
    id: TorrentID = id,
    uploaded: Int64 = 0,
    downloaded: Int64 = 30,
    wantedDone: Int64 = 30
) -> EngineStatus {
    EngineStatus(
        id: id,
        state: state,
        isPaused: paused,
        progress: 0.5,
        downloadRate: 100,
        uploadRate: 0,
        uploaded: uploaded,
        downloaded: downloaded,
        wantedDone: wantedDone
    )
}

@MainActor
private func harnessWithMetadata() throws -> Harness {
    let harness = Harness()
    try harness.store.add(.magnet("magnet:?xt=urn:btih:abc"), savePath: downloads)
    harness.store.handle(.metadataReceived(id, name: "Album", files: files))
    return harness
}

@MainActor
private func storeWithMetadata() throws -> (TorrentStore, FakeEngine) {
    let harness = try harnessWithMetadata()
    return (harness.store, harness.engine)
}

@MainActor
private func downloadingHarness() throws -> Harness {
    let harness = try harnessWithMetadata()
    harness.store.confirm(FileSelection(files: files, selected: [0, 1]), for: id)
    harness.store.handle(.statusesUpdated([status(.downloading)]))
    return harness
}

@MainActor
@Test func addedMagnetWaitsForMetadata() throws {
    let store = Harness().store

    try store.add(.magnet("magnet:?xt=urn:btih:abc"), savePath: downloads)

    #expect(store.torrents.map(\.status) == [.fetchingMetadata])
}

@MainActor
@Test func metadataArrivalAsksToChooseFiles() throws {
    let (store, _) = try storeWithMetadata()

    #expect(store.torrents.first?.status == .chooseFiles)
    #expect(store.torrents.first?.name == "Album")
}

@MainActor
@Test func confirmingSelectionDownloadsOnlyChosenFiles() throws {
    let (store, engine) = try storeWithMetadata()

    store.confirm(FileSelection(files: files, selected: [1]), for: id)

    #expect(engine.priorities[id] == [.skip, .normal])
    #expect(engine.resumed == [id])
}

@MainActor
@Test func emptySelectionDoesNotStartDownload() throws {
    let (store, engine) = try storeWithMetadata()

    store.confirm(FileSelection(files: files), for: id)

    #expect(engine.resumed.isEmpty)
    #expect(store.torrents.first?.status == .chooseFiles)
}

@MainActor
@Test func changingSelectionAfterStartUpdatesPrioritiesWithoutResuming() throws {
    let (store, engine) = try storeWithMetadata()
    store.confirm(FileSelection(files: files, selected: [1]), for: id)

    store.confirm(FileSelection(files: files, selected: [0, 1]), for: id)

    #expect(engine.priorities[id] == [.normal, .normal])
    #expect(engine.resumed == [id])
}

@MainActor
@Test func resumeIsIgnoredUntilFilesAreChosen() throws {
    let (store, engine) = try storeWithMetadata()

    store.resume(id)

    #expect(engine.resumed.isEmpty)
}

@MainActor
@Test func statusUpdateShowsDownloading() throws {
    let (store, _) = try storeWithMetadata()
    store.confirm(FileSelection(files: files, selected: [0]), for: id)

    store.handle(.statusesUpdated([status(.downloading)]))

    #expect(store.torrents.first?.status == .downloading)
}

@MainActor
@Test func progressStaysEmptyUntilFilesAreChosen() throws {
    let (store, _) = try storeWithMetadata()

    store.handle(.statusesUpdated([EngineStatus(id: id, state: .finished, isPaused: true, progress: 1, downloadRate: 0, uploadRate: 0, uploaded: 0, downloaded: 0, wantedDone: 0)]))

    #expect(store.torrents.first?.progress == 0)
}

@MainActor
@Test func pausedTorrentShowsPaused() throws {
    let (store, _) = try storeWithMetadata()
    store.confirm(FileSelection(files: files, selected: [0]), for: id)

    store.handle(.statusesUpdated([status(.downloading, paused: true)]))

    #expect(store.torrents.first?.status == .paused)
}

@MainActor
@Test func updateForOtherTorrentKeepsExistingStatus() throws {
    let (store, _) = try storeWithMetadata()
    store.confirm(FileSelection(files: files, selected: [0]), for: id)
    store.handle(.statusesUpdated([status(.downloading)]))

    store.handle(.statusesUpdated([status(.seeding, id: TorrentID("other"))]))

    #expect(store.torrents.first?.status == .downloading)
}

@MainActor
@Test func torrentErrorFromEngineShowsError() throws {
    let harness = try downloadingHarness()

    harness.store.handle(.statusesUpdated([EngineStatus(id: id, state: .downloading, isPaused: true, progress: 0.5, downloadRate: 0, uploadRate: 0, uploaded: 0, downloaded: 0, wantedDone: 0, error: "Disk full")]))

    #expect(harness.store.torrents.first?.status == .error("Disk full"))
}

@MainActor
@Test func torrentRecoversWhenEngineErrorClears() throws {
    let harness = try downloadingHarness()
    harness.store.handle(.statusesUpdated([EngineStatus(id: id, state: .downloading, isPaused: true, progress: 0.5, downloadRate: 0, uploadRate: 0, uploaded: 0, downloaded: 0, wantedDone: 0, error: "Disk full")]))

    harness.store.handle(.statusesUpdated([status(.downloading)]))

    #expect(harness.store.torrents.first?.status == .downloading)
}

@MainActor
@Test func nonFatalEngineFailureIsReportedWithTorrentName() throws {
    let (store, _) = try storeWithMetadata()

    store.handle(.failed(id, message: "failed to rename file 3: File exists"))

    #expect(store.errors == ["Album: failed to rename file 3: File exists"])
    #expect(store.torrents.first?.status == .chooseFiles)
}

@MainActor
@Test func addingSameTorrentTwiceKeepsOneRow() throws {
    let (store, _) = try storeWithMetadata()

    try store.add(.magnet("magnet:?xt=urn:btih:abc"), savePath: downloads)

    #expect(store.torrents.count == 1)
}

@MainActor
@Test func invalidTorrentIsNotAdded() {
    let harness = Harness()
    harness.engine.failAdd = true
    let store = harness.store

    #expect(throws: FakeEngine.AddError.self) {
        try store.add(.magnet("not a magnet"), savePath: downloads)
    }

    #expect(store.torrents.isEmpty)
}

@MainActor
@Test func restoredTorrentKeepsItsChosenFiles() {
    let store = Harness().store

    store.handle(.restored(id, name: "Album", files: files, wanted: [1]))

    #expect(store.torrents.first?.selection?.selected == [1])
}

@MainActor
@Test func restoredTorrentWithoutChosenFilesAsksToChooseFiles() {
    let store = Harness().store

    store.handle(.restored(id, name: "Album", files: files, wanted: []))

    #expect(store.torrents.first?.status == .chooseFiles)
}

@MainActor
@Test func restoredMagnetWithoutMetadataWaitsForMetadata() {
    let store = Harness().store

    store.handle(.restored(id, name: "Album", files: nil, wanted: []))

    #expect(store.torrents.first?.status == .fetchingMetadata)
}

@MainActor
@Test func changingSelectionOfRestoredTorrentDoesNotResumeIt() {
    let harness = Harness()
    let (store, engine) = (harness.store, harness.engine)
    store.handle(.restored(id, name: "Album", files: files, wanted: [1]))

    store.confirm(FileSelection(files: files, selected: [0, 1]), for: id)

    #expect(engine.resumed.isEmpty)
}

@MainActor
@Test func unreadableSavedTorrentIsReported() {
    let store = Harness().store

    store.handle(.restoreFailed(message: "abc.resume: invalid data"))

    #expect(store.errors == ["abc.resume: invalid data"])
}

@MainActor
@Test func removingTorrentDropsItsRowAndKeepsFiles() async throws {
    let harness = try harnessWithMetadata()

    await harness.store.remove(id, trashingFiles: false)

    #expect(harness.store.torrents.isEmpty)
    #expect(harness.engine.removed == [id])
    #expect(harness.trasher.trashed.isEmpty)
}

@MainActor
@Test func removingWithTrashMovesTorrentFolderAndPartFileToTrash() async throws {
    let harness = try harnessWithMetadata()
    harness.trasher.folderContents["Album"] = ["01.flac", "02.flac.part", ".DS_Store"]

    await harness.store.remove(id, trashingFiles: true)

    #expect(harness.trasher.trashed == [downloads.appending(path: "Album"), downloads.appending(path: ".abc.parts")])
}

@MainActor
@Test func removingWithTrashKeepsFilesTheUserAddedToTheTorrentFolder() async throws {
    let harness = try harnessWithMetadata()
    harness.trasher.folderContents["Album"] = ["01.flac", "02.flac.part", "cover-i-made.jpg"]

    await harness.store.remove(id, trashingFiles: true)

    #expect(harness.trasher.trashed == [
        downloads.appending(path: "Album/01.flac"),
        downloads.appending(path: "Album/02.flac.part"),
        downloads.appending(path: ".abc.parts"),
    ])
}

@MainActor
@Test func unreadableTorrentFolderIsReportedAndNothingIsTrashed() async throws {
    let harness = try harnessWithMetadata()
    harness.trasher.failListing = true

    await harness.store.remove(id, trashingFiles: true)

    #expect(harness.trasher.trashed.isEmpty)
    #expect(harness.store.errors.count == 1)
}

@MainActor
@Test func removingSingleFileTorrentTrashesOnlyItsFileOnDisk() async throws {
    let harness = Harness()
    harness.engine.filePathsOnDisk = ["archive.zip.part"]
    try harness.store.add(.magnet("magnet:?xt=urn:btih:abc"), savePath: downloads)
    harness.store.handle(.metadataReceived(id, name: "archive.zip", files: [FileEntry(index: 0, path: "archive.zip", size: 5)]))

    await harness.store.remove(id, trashingFiles: true)

    #expect(harness.trasher.trashed == [downloads.appending(path: "archive.zip.part"), downloads.appending(path: ".abc.parts")])
}

@MainActor
@Test func removingWithTrashKeepsUnrelatedPartFileWithTheSameName() async throws {
    let harness = Harness()
    harness.engine.filePathsOnDisk = ["archive.zip"]
    try harness.store.add(.magnet("magnet:?xt=urn:btih:abc"), savePath: downloads)
    harness.store.handle(.metadataReceived(id, name: "archive.zip", files: [FileEntry(index: 0, path: "archive.zip", size: 5)]))

    await harness.store.remove(id, trashingFiles: true)

    #expect(!harness.trasher.trashed.contains(downloads.appending(path: "archive.zip.part")))
}

@MainActor
@Test func removingSingleFileTorrentKeepsFolderWithTheSameName() async throws {
    let harness = Harness()
    harness.engine.filePathsOnDisk = ["Photos"]
    harness.trasher.folderContents["Photos"] = ["holiday.jpg"]
    try harness.store.add(.magnet("magnet:?xt=urn:btih:abc"), savePath: downloads)
    harness.store.handle(.metadataReceived(id, name: "Photos", files: [FileEntry(index: 0, path: "Photos", size: 5)]))

    await harness.store.remove(id, trashingFiles: true)

    #expect(harness.trasher.trashed == [downloads.appending(path: ".abc.parts")])
}

@MainActor
@Test func removingMagnetWithoutMetadataTrashesOnlyPartFile() async throws {
    let harness = Harness()
    harness.engine.filePathsOnDisk = []
    try harness.store.add(.magnet("magnet:?xt=urn:btih:abc"), savePath: downloads)

    await harness.store.remove(id, trashingFiles: true)

    #expect(harness.trasher.trashed == [downloads.appending(path: ".abc.parts")])
}

@MainActor
@Test func trashFailureIsReported() async throws {
    let harness = try harnessWithMetadata()
    harness.trasher.fail = true

    await harness.store.remove(id, trashingFiles: true)

    #expect(harness.store.errors.count == 2)
}

@MainActor
@Test func finishingDownloadSendsNotification() throws {
    let harness = try downloadingHarness()

    harness.store.handle(.statusesUpdated([status(.finished)]))

    #expect(harness.notifier.finished == ["Album"])
}

@MainActor
@Test func restoredFinishedTorrentDoesNotNotify() {
    let harness = Harness()
    harness.store.handle(.restored(id, name: "Album", files: files, wanted: [0]))

    harness.store.handle(.statusesUpdated([status(.finished)]))

    #expect(harness.notifier.finished.isEmpty)
}

@MainActor
@Test func seedingStopsWhenUploadReachesDownload() throws {
    let harness = try downloadingHarness()

    harness.store.handle(.statusesUpdated([status(.seeding, uploaded: 30)]))

    #expect(harness.engine.paused == [id])
}

@MainActor
@Test func seedingContinuesBelowRatio() throws {
    let harness = try downloadingHarness()

    harness.store.handle(.statusesUpdated([status(.seeding, uploaded: 29)]))

    #expect(harness.engine.paused.isEmpty)
}

@MainActor
@Test func ratioUsesCompletedBytesWhenDataCameFromDisk() throws {
    let harness = try downloadingHarness()

    harness.store.handle(.statusesUpdated([status(.seeding, uploaded: 29, downloaded: 0, wantedDone: 30)]))

    #expect(harness.engine.paused.isEmpty)
}

@MainActor
@Test func downloadingTorrentIsNeverStoppedByRatio() throws {
    let harness = try downloadingHarness()

    harness.store.handle(.statusesUpdated([status(.downloading, uploaded: 100)]))

    #expect(harness.engine.paused.isEmpty)
}

@MainActor
@Test func torrentResumedAfterRatioStopKeepsSeeding() throws {
    let harness = try downloadingHarness()
    harness.store.handle(.statusesUpdated([status(.seeding, uploaded: 30)]))

    harness.store.handle(.statusesUpdated([status(.seeding, uploaded: 40)]))

    #expect(harness.engine.paused == [id])
}

@MainActor
@Test func activeDownloadKeepsMacAwake() throws {
    let harness = try downloadingHarness()

    #expect(harness.store.isDownloading)
}

@MainActor
@Test func onlySeedingDoesNotKeepMacAwake() throws {
    let harness = try downloadingHarness()

    harness.store.handle(.statusesUpdated([status(.seeding)]))

    #expect(!harness.store.isDownloading)
}

@MainActor
@Test func pausedTorrentShowsNoTransferRates() throws {
    let harness = try downloadingHarness()

    harness.store.handle(.statusesUpdated([status(.downloading, paused: true)]))

    #expect(harness.store.torrents.first?.downloadRate == 0)
}

@MainActor
@Test func openingMagnetLinkAddsTorrent() throws {
    let harness = Harness()

    harness.store.open([try #require(URL(string: "magnet:?xt=urn:btih:abc"))], savePath: downloads)

    #expect(harness.store.torrents.map(\.id) == [id])
}

@MainActor
@Test func openingTorrentFileAddsTorrent() {
    let harness = Harness()

    harness.store.open([URL(fileURLWithPath: "/tmp/album.torrent")], savePath: downloads)

    #expect(harness.store.torrents.count == 1)
}

@MainActor
@Test func openingOtherFileIsReported() {
    let harness = Harness()

    harness.store.open([URL(fileURLWithPath: "/tmp/notes.txt")], savePath: downloads)

    #expect(harness.store.torrents.isEmpty)
    #expect(harness.store.errors == ["notes.txt is not a torrent file or magnet link."])
}

@MainActor
@Test func failedOpenIsReported() {
    let harness = Harness()
    harness.engine.failAdd = true

    harness.store.open([URL(fileURLWithPath: "/tmp/broken.torrent")], savePath: downloads)

    #expect(harness.store.errors.count == 1)
}

@MainActor
@Test func metadataArrivalOpensFilePicker() throws {
    let (store, _) = try storeWithMetadata()

    #expect(store.nextTorrentAwaitingPicker()?.id == id)
    #expect(store.nextTorrentAwaitingPicker() == nil)
}

@MainActor
@Test func removedTorrentDoesNotOpenFilePicker() async throws {
    let (store, _) = try storeWithMetadata()

    await store.remove(id, trashingFiles: false)

    #expect(store.nextTorrentAwaitingPicker() == nil)
}

@MainActor
@Test func torrentWithFilesAlreadyChosenDoesNotOpenFilePicker() throws {
    let (store, _) = try storeWithMetadata()

    store.confirm(FileSelection(files: files, selected: [0]), for: id)

    #expect(store.nextTorrentAwaitingPicker() == nil)
}

@MainActor
@Test func metadataArrivalNotifiesThatFilesCanBeChosen() throws {
    let harness = try harnessWithMetadata()

    #expect(harness.notifier.filesReady == ["Album"])
}
