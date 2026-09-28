import Foundation

public enum TrashTargets {
    private static let systemFiles: Set<String> = [".DS_Store"]

    public static func urls(
        files: [FileEntry]?,
        savePath: URL,
        partFileName: String,
        filesInFolder: (URL) throws -> [String]
    ) throws -> [URL] {
        let byRoot = Dictionary(grouping: files ?? []) { String($0.path.split(separator: "/").first ?? "") }
        var urls: [URL] = []

        for (root, entries) in byRoot.sorted(by: { $0.key < $1.key }) {
            let owned = Set(entries.flatMap { [$0.path, "\($0.path).part"] })

            if entries.count == 1, entries[0].path == root {
                urls += owned.sorted().map { savePath.appending(path: $0) }
                continue
            }

            let folder = savePath.appending(path: root)
            let present = try filesInFolder(folder)
                .filter { !systemFiles.contains(($0 as NSString).lastPathComponent) }
                .map { "\(root)/\($0)" }

            if Set(present).isSubset(of: owned) {
                urls.append(folder)
            } else {
                urls += present.filter(owned.contains).sorted().map { savePath.appending(path: $0) }
            }
        }

        return urls + [savePath.appending(path: partFileName)]
    }
}
