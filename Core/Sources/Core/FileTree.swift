import Foundation

public struct FileNode: Identifiable, Equatable, Sendable {
    public enum Kind: Equatable, Sendable {
        case folder
        case file(index: Int)
    }

    public let id: String
    public let name: String
    public let kind: Kind
    public let size: Int64
    public let fileIndices: [Int]
    public let children: [FileNode]?

    static func file(_ entry: FileEntry, name: String) -> FileNode {
        FileNode(id: entry.path, name: name, kind: .file(index: entry.index), size: entry.size, fileIndices: [entry.index], children: nil)
    }

    static func folder(id: String, name: String, children: [FileNode]) -> FileNode {
        FileNode(
            id: id,
            name: name,
            kind: .folder,
            size: children.reduce(0) { $0 + $1.size },
            fileIndices: children.flatMap(\.fileIndices),
            children: children
        )
    }
}

public enum FileTree {
    public static func build(from files: [FileEntry]) -> [FileNode] {
        let items = files.map { (entry: $0, components: $0.path.split(separator: "/").map(String.init)) }

        return nodes(for: items, parentPath: "")
    }

    public static func filter(_ nodes: [FileNode], matching query: String) -> [FileNode] {
        let query = query.trimmingCharacters(in: .whitespaces)
        guard !query.isEmpty else { return nodes }

        return nodes.compactMap { filter($0, matching: query) }
    }

    private static func filter(_ node: FileNode, matching query: String) -> FileNode? {
        if node.name.localizedCaseInsensitiveContains(query) {
            return node
        }

        guard let children = node.children else { return nil }

        let matches = children.compactMap { filter($0, matching: query) }
        return matches.isEmpty ? nil : .folder(id: node.id, name: node.name, children: matches)
    }

    private static func nodes(for items: [(entry: FileEntry, components: [String])], parentPath: String) -> [FileNode] {
        var files: [FileNode] = []
        var groups: [String: [(entry: FileEntry, components: [String])]] = [:]

        for item in items {
            if item.components.count == 1 {
                files.append(.file(item.entry, name: item.components[0]))
            } else {
                groups[item.components[0], default: []].append((item.entry, Array(item.components.dropFirst())))
            }
        }

        let folders = groups.map { name, children in
            let path = parentPath.isEmpty ? name : "\(parentPath)/\(name)"
            return FileNode.folder(id: path, name: name, children: nodes(for: children, parentPath: path))
        }

        return sortedByName(folders) + sortedByName(files)
    }

    private static func sortedByName(_ nodes: [FileNode]) -> [FileNode] {
        nodes.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }
}
