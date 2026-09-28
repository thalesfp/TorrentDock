import Core
import SwiftUI
import UniformTypeIdentifiers

struct TorrentListView: View {
    let store: TorrentStore
    let appDelegate: AppDelegate

    @Environment(\.openWindow) private var openWindow
    @State private var selectedID: TorrentID?
    @State private var pickingFilesFor: TorrentItem?
    @State private var isImporting = false
    @State private var isAddingMagnet = false
    @State private var removing: TorrentItem?

    private var selectedItem: TorrentItem? {
        store.torrents.first { $0.id == selectedID }
    }

    var body: some View {
        VSplitView {
            table
                .frame(minHeight: 160)
            TorrentDetailView(item: selectedItem) { selection, id in
                store.confirm(selection, for: id)
            }
            .frame(minHeight: 200)
        }
        .dropDestination(for: URL.self) { urls, _ in
            store.open(urls, savePath: DownloadFolder.url)
            return true
        }
        .toolbar {
            Button("Add Torrent File", systemImage: "doc.badge.plus") { isImporting = true }
            Button("Add Magnet Link", systemImage: "link.badge.plus") { isAddingMagnet = true }
            Button("Choose Files", systemImage: "checklist") { pickingFilesFor = selectedItem }
                .disabled(selectedItem?.files == nil)
            Button("Pause", systemImage: "pause.fill") { selectedID.map(store.pause) }
                .disabled(selectedItem?.selection == nil)
            Button("Resume", systemImage: "play.fill") { selectedID.map(store.resume) }
                .disabled(selectedItem?.selection == nil)
            Button("Remove", systemImage: "trash") { removing = selectedItem }
                .disabled(selectedItem == nil)
        }
        .onDeleteCommand { removing = selectedItem }
        .confirmationDialog(
            "Remove “\(removing?.name ?? "")”?",
            isPresented: .constant(removing != nil),
            presenting: removing
        ) { item in
            Button("Remove") { remove(item, trashingFiles: false) }
            Button("Remove and Move Files to Trash", role: .destructive) { remove(item, trashingFiles: true) }
            Button("Cancel", role: .cancel) { removing = nil }
        } message: { _ in
            Text("Downloaded files stay on disk unless you move them to the Trash.")
        }
        .fileImporter(isPresented: $isImporting, allowedContentTypes: [.torrent], allowsMultipleSelection: true) { result in
            switch result {
            case let .success(urls): store.open(urls, savePath: DownloadFolder.url)
            case let .failure(error): store.report(error)
            }
        }
        .sheet(isPresented: $isAddingMagnet) {
            MagnetLinkSheet { uri in
                store.open(.magnet(uri), savePath: DownloadFolder.url)
            }
        }
        .sheet(item: $pickingFilesFor, onDismiss: presentNextPicker) { item in
            if let files = item.files {
                FilePickerSheet(item: item, files: files) { selection in
                    store.confirm(selection, for: item.id)
                }
            }
        }
        .onChange(of: store.awaitingPicker, initial: true) { presentNextPicker() }
        .alert("Something went wrong", isPresented: .constant(!store.errors.isEmpty)) {
            Button("OK") { store.dismissErrors() }
        } message: {
            Text(store.errors.joined(separator: "\n"))
        }
        .onAppear {
            appDelegate.showMainWindow = { [openWindow] in openWindow(id: "main") }
        }
        .frame(minWidth: 700, minHeight: 420)
    }

    private var table: some View {
        Table(store.torrents, selection: $selectedID) {
            TableColumn("Name", value: \.name)
            TableColumn("Progress") { item in
                ProgressView(value: item.progress)
            }
            TableColumn("Status") { item in
                Text(item.status.label)
            }
            .width(min: 110)
            TableColumn("Down") { item in
                Text(rate(item.downloadRate))
            }
            .width(80)
            TableColumn("Up") { item in
                Text(rate(item.uploadRate))
            }
            .width(80)
        }
        .contextMenu(forSelectionType: TorrentID.self) { _ in } primaryAction: { ids in
            pickingFilesFor = store.torrents.first { ids.contains($0.id) && $0.files != nil }
        }
    }

    private func presentNextPicker() {
        while pickingFilesFor == nil, !store.awaitingPicker.isEmpty {
            pickingFilesFor = store.nextTorrentAwaitingPicker()
        }
    }

    private func remove(_ item: TorrentItem, trashingFiles: Bool) {
        removing = nil
        Task { await store.remove(item.id, trashingFiles: trashingFiles) }
    }

    private func rate(_ bytesPerSecond: Int) -> String {
        guard bytesPerSecond > 0 else { return "" }

        return "\(Int64(bytesPerSecond).formatted(.byteCount(style: .file)))/s"
    }
}

private struct TorrentDetailView: View {
    let item: TorrentItem?
    let onConfirm: (FileSelection, TorrentID) -> Void

    var body: some View {
        if let item, let files = item.files {
            FileSelectionEditor(
                initial: item.selection ?? FileSelection(files: files, selected: Set(files.map(\.index))),
                confirmTitle: item.selection == nil ? "Download" : "Apply",
                requiresChange: item.selection != nil,
                onConfirm: { onConfirm($0, item.id) },
                onCancel: {}
            )
            .id("\(item.id.rawValue)-\(item.selection?.selected.sorted() ?? [])")
            .padding()
        } else {
            Text(item == nil ? "Select a torrent to see its files." : "Waiting for the file list…")
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

extension DisplayStatus {
    var label: String {
        switch self {
        case .fetchingMetadata: "Fetching metadata…"
        case .chooseFiles: "Choose files"
        case .checking: "Checking"
        case .downloading: "Downloading"
        case .finished: "Finished"
        case .seeding: "Seeding"
        case .paused: "Paused"
        case let .error(message): "Error: \(message)"
        }
    }
}
