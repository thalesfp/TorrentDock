import AppKit
import SwiftUI

struct SettingsView: View {
    @AppStorage(DownloadFolder.key) private var folderPath = URL.downloadsDirectory.path
    @State private var isChoosingFolder = false
    @State private var message: String?

    var body: some View {
        Form {
            LabeledContent("Download folder") {
                HStack {
                    Text((folderPath as NSString).abbreviatingWithTildeInPath)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Button("Change…") { isChoosingFolder = true }
                }
            }

            LabeledContent("Default app") {
                Button("Open Magnet Links and .torrent Files with TorrentDock") {
                    Task { await makeDefaultApp() }
                }
            }

            if let message {
                Text(message)
                    .foregroundStyle(.secondary)
            }
        }
        .fileImporter(isPresented: $isChoosingFolder, allowedContentTypes: [.folder]) { result in
            switch result {
            case let .success(url): folderPath = url.path
            case let .failure(error): message = error.localizedDescription
            }
        }
        .padding()
        .frame(width: 560)
    }

    private func makeDefaultApp() async {
        do {
            try await NSWorkspace.shared.setDefaultApplication(at: Bundle.main.bundleURL, toOpenURLsWithScheme: "magnet")
            try await NSWorkspace.shared.setDefaultApplication(at: Bundle.main.bundleURL, toOpen: .torrent)
            message = "TorrentDock now opens magnet links and .torrent files."
        } catch {
            message = error.localizedDescription
        }
    }
}
