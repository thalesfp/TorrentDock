import Core
import Testing

private let files = [
    FileEntry(index: 0, path: "Show/Season 1/E01.mkv", size: 100),
    FileEntry(index: 1, path: "Show/Season 1/E02.mkv", size: 200),
    FileEntry(index: 2, path: "Show/Season 2/E01.mkv", size: 300),
    FileEntry(index: 3, path: "Show/readme.txt", size: 1),
]

private func findNode(_ id: String, in nodes: [FileNode]) -> FileNode? {
    for node in nodes {
        if node.id == id { return node }
        if let match = node.children.flatMap({ findNode(id, in: $0) }) { return match }
    }
    return nil
}

@Test func groupsTorrentFilesIntoFoldersWithFoldersFirst() {
    let tree = FileTree.build(from: files)

    let show = tree.first
    #expect(tree.count == 1)
    #expect(show?.children?.map(\.name) == ["Season 1", "Season 2", "readme.txt"])
    #expect(show?.size == 601)
}

@Test func showsSingleFileTorrentAsOneFile() {
    let tree = FileTree.build(from: [FileEntry(index: 0, path: "movie.mkv", size: 10)])

    #expect(tree.map(\.kind) == [.file(index: 0)])
}

@Test func selectingFolderSelectsEveryFileBelowIt() {
    let tree = FileTree.build(from: files)
    var selection = FileSelection(files: files)

    guard let show = findNode("Show", in: tree) else { Issue.record("missing folder"); return }
    selection.toggle(show)

    #expect(selection.selected == [0, 1, 2, 3])
}

@Test func folderWithSomeSelectedFilesIsMixed() {
    let tree = FileTree.build(from: files)

    let selection = FileSelection(files: files, selected: [0])

    guard let season1 = findNode("Show/Season 1", in: tree) else { Issue.record("missing folder"); return }
    #expect(selection.state(of: season1) == .mixed)
}

@Test func togglingMixedFolderSelectsAllItsFiles() {
    let tree = FileTree.build(from: files)
    var selection = FileSelection(files: files, selected: [0])

    guard let season1 = findNode("Show/Season 1", in: tree) else { Issue.record("missing folder"); return }
    selection.toggle(season1)

    #expect(selection.state(of: season1) == .on)
}

@Test func togglingSelectedFolderDeselectsItsFiles() {
    let tree = FileTree.build(from: files)
    var selection = FileSelection(files: files, selected: [0, 1, 3])

    guard let season1 = findNode("Show/Season 1", in: tree) else { Issue.record("missing folder"); return }
    selection.toggle(season1)

    #expect(selection.selected == [3])
}

@Test func footerTotalsCountSelectedFilesAndBytes() {
    let selection = FileSelection(files: files, selected: [1, 2])

    #expect(selection.selectedCount == 2)
    #expect(selection.selectedSize == 500)
    #expect(selection.totalSize == 601)
}

@Test func prioritiesDownloadSelectedFilesAndSkipTheRest() {
    let selection = FileSelection(files: files, selected: [1, 3])

    #expect(selection.priorities == [.skip, .normal, .skip, .normal])
}

@Test func prioritiesSkipFileIndicesMissingFromTheList() {
    let listed = [
        FileEntry(index: 0, path: "a.mkv", size: 1),
        FileEntry(index: 2, path: "b.mkv", size: 1),
    ]

    let selection = FileSelection(files: listed, selected: [0, 2])

    #expect(selection.priorities == [.normal, .skip, .normal])
}

@Test func filterKeepsMatchingFilesAndTheirFolders() {
    let tree = FileTree.build(from: files)

    let filtered = FileTree.filter(tree, matching: "e02")

    #expect(filtered.first?.fileIndices == [1])
    #expect(findNode("Show/Season 1/E02.mkv", in: filtered) != nil)
}

@Test func filterMatchingFolderNameKeepsAllItsFiles() {
    let tree = FileTree.build(from: files)

    let filtered = FileTree.filter(tree, matching: "season 2")

    #expect(filtered.first?.fileIndices == [2])
}

@Test func selectAllWhileFilteredSelectsOnlyVisibleFiles() {
    let filtered = FileTree.filter(FileTree.build(from: files), matching: "E01")
    var selection = FileSelection(files: files, selected: [3])

    selection.select(filtered)

    #expect(selection.selected == [0, 2, 3])
}

@Test func emptySelectionCannotBeConfirmed() {
    let selection = FileSelection(files: files)

    #expect(!selection.canConfirm)
}
