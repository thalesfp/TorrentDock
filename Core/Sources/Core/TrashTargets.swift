import Foundation

public enum TrashTargets {
    public static func urls(for id: TorrentID, files: [FileEntry]?, savePath: URL) -> [URL] {
        let roots = Set((files ?? []).compactMap { $0.path.split(separator: "/").first.map(String.init) })

        let names = roots.sorted().flatMap { [$0, "\($0).part"] }

        return names.map { savePath.appending(path: $0) } + [savePath.appending(path: ".\(id.rawValue).parts")]
    }
}
