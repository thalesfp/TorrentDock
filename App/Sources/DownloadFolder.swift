import Foundation
import UniformTypeIdentifiers

enum DownloadFolder {
    static let key = "downloadFolder"

    static var url: URL {
        guard let path = UserDefaults.standard.string(forKey: key) else { return .downloadsDirectory }

        return URL(fileURLWithPath: path, isDirectory: true)
    }
}

extension UTType {
    static let torrent = UTType(importedAs: "org.bittorrent.torrent")
}
