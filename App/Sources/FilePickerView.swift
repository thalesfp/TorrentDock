import Core
import SwiftUI

struct FilePickerSheet: View {
    let item: TorrentItem
    let files: [FileEntry]
    let onConfirm: (FileSelection) -> Void

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(item.name)
                .font(.headline)
                .lineLimit(1)

            FileSelectionEditor(
                initial: item.selection ?? FileSelection(files: files, selected: Set(files.map(\.index))),
                confirmTitle: item.selection == nil ? "Download" : "Apply",
                requiresChange: false,
                onConfirm: { selection in
                    onConfirm(selection)
                    dismiss()
                },
                onCancel: { dismiss() }
            )
        }
        .padding()
        .frame(minWidth: 620, minHeight: 460)
    }
}

struct FileSelectionEditor: View {
    let initial: FileSelection
    let confirmTitle: String
    let requiresChange: Bool
    let onConfirm: (FileSelection) -> Void
    let onCancel: () -> Void

    @State private var selection: FileSelection
    @State private var query = ""
    private let tree: [FileNode]

    init(
        initial: FileSelection,
        confirmTitle: String,
        requiresChange: Bool,
        onConfirm: @escaping (FileSelection) -> Void,
        onCancel: @escaping () -> Void
    ) {
        self.initial = initial
        self.confirmTitle = confirmTitle
        self.requiresChange = requiresChange
        self.onConfirm = onConfirm
        self.onCancel = onCancel
        _selection = State(initialValue: initial)
        tree = FileTree.build(from: initial.files)
    }

    private var visible: [FileNode] {
        FileTree.filter(tree, matching: query)
    }

    private var canConfirm: Bool {
        selection.canConfirm && (!requiresChange || selection != initial)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                TextField("Filter", text: $query)
                    .textFieldStyle(.roundedBorder)
                Button("Select All") { selection.select(visible) }
                Button("Select None") { selection.deselect(visible) }
            }

            List(visible, children: \.children) { node in
                FileRow(node: node, state: selection.state(of: node)) {
                    selection.toggle(node)
                }
            }

            HStack {
                Text(summary)
                    .foregroundStyle(.secondary)
                Spacer()
                Button(requiresChange ? "Revert" : "Cancel", role: .cancel) {
                    selection = initial
                    onCancel()
                }
                .disabled(requiresChange && selection == initial)
                Button(confirmTitle) { onConfirm(selection) }
                    .keyboardShortcut(.defaultAction)
                    .disabled(!canConfirm)
            }
        }
    }

    private var summary: String {
        let selected = selection.selectedSize.formatted(.byteCount(style: .file))
        let total = selection.totalSize.formatted(.byteCount(style: .file))

        return "\(selection.selectedCount) of \(selection.files.count) files · \(selected) of \(total)"
    }
}

private struct FileRow: View {
    let node: FileNode
    let state: CheckState
    let onToggle: () -> Void

    var body: some View {
        HStack {
            Button(action: onToggle) {
                Image(systemName: checkboxImage)
                    .foregroundStyle(state == .off ? Color.secondary : Color.accentColor)
            }
            .buttonStyle(.plain)

            Image(systemName: node.children == nil ? "doc" : "folder")
                .foregroundStyle(.secondary)
            Text(node.name)
                .lineLimit(1)
                .truncationMode(.middle)
            Spacer()
            Text(node.size.formatted(.byteCount(style: .file)))
                .foregroundStyle(.secondary)
                .monospacedDigit()
        }
    }

    private var checkboxImage: String {
        switch state {
        case .on: "checkmark.square.fill"
        case .off: "square"
        case .mixed: "minus.square.fill"
        }
    }
}
