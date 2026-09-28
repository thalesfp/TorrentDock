public enum CheckState: Equatable, Sendable {
    case on
    case off
    case mixed
}

public enum FilePriority: Equatable, Sendable {
    case skip
    case normal
}

public struct FileSelection: Equatable, Sendable {
    public let files: [FileEntry]
    public private(set) var selected: Set<Int>

    public init(files: [FileEntry], selected: Set<Int> = []) {
        self.files = files
        self.selected = selected
    }

    public func state(of node: FileNode) -> CheckState {
        let count = node.fileIndices.count { selected.contains($0) }

        switch count {
        case 0: return .off
        case node.fileIndices.count: return .on
        default: return .mixed
        }
    }

    public mutating func toggle(_ node: FileNode) {
        if state(of: node) == .on {
            deselect([node])
        } else {
            select([node])
        }
    }

    public mutating func select(_ nodes: [FileNode]) {
        selected.formUnion(nodes.flatMap(\.fileIndices))
    }

    public mutating func deselect(_ nodes: [FileNode]) {
        selected.subtract(nodes.flatMap(\.fileIndices))
    }

    public var selectedCount: Int {
        files.count { selected.contains($0.index) }
    }

    public var selectedSize: Int64 {
        files.filter { selected.contains($0.index) }.reduce(0) { $0 + $1.size }
    }

    public var totalSize: Int64 {
        files.reduce(0) { $0 + $1.size }
    }

    public var canConfirm: Bool {
        selectedCount > 0
    }

    public var priorities: [FilePriority] {
        let count = (files.map(\.index).max() ?? -1) + 1

        return (0..<count).map { selected.contains($0) ? .normal : .skip }
    }
}
