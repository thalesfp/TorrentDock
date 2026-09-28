import Core
import Observation

@MainActor
@Observable
final class FileSelectionModel {
    let initial: FileSelection
    private(set) var selection: FileSelection
    private(set) var visible: [FileNode]
    private(set) var filterGeneration = 0
    private(set) var selectionGeneration = 0

    var query = "" {
        didSet {
            guard query != oldValue else { return }

            visible = FileTree.filter(tree, matching: query)
            filterGeneration += 1
        }
    }

    @ObservationIgnored private let tree: [FileNode]

    init(initial: FileSelection) {
        self.initial = initial
        selection = initial
        tree = FileTree.build(from: initial.files)
        visible = tree
    }

    var isChanged: Bool {
        selection != initial
    }

    func toggle(_ node: FileNode) {
        selection.toggle(node)
        selectionGeneration += 1
    }

    func selectVisible() {
        selection.select(visible)
        selectionGeneration += 1
    }

    func deselectVisible() {
        selection.deselect(visible)
        selectionGeneration += 1
    }

    func revert() {
        selection = initial
        selectionGeneration += 1
    }
}
