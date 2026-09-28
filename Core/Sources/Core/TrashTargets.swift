import Foundation

public enum TrashTargets {
    private static let systemFiles: Set<String> = [".DS_Store"]

    public static func urls(
        filePaths: [String],
        savePath: URL,
        partFileName: String,
        filesInFolder: (URL) throws -> [String]
    ) throws -> [URL] {
        let byRoot = Dictionary(grouping: filePaths) { String($0.split(separator: "/").first ?? "") }
        var urls: [URL] = []

        for (root, paths) in byRoot.sorted(by: { $0.key < $1.key }) {
            let owned = Set(paths)

            if paths == [root] {
                urls.append(savePath.appending(path: root))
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
