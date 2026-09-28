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

    @State private var model: FileSelectionModel?

    var body: some View {
        Group {
            if let model {
                FileSelectionContent(
                    model: model,
                    confirmTitle: confirmTitle,
                    requiresChange: requiresChange,
                    onConfirm: onConfirm,
                    onCancel: onCancel
                )
            } else {
                ProgressView()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .onAppear {
            if model == nil {
                model = FileSelectionModel(initial: initial)
            }
        }
    }
}

private struct FileSelectionContent: View {
    @Bindable var model: FileSelectionModel
    let confirmTitle: String
    let requiresChange: Bool
    let onConfirm: (FileSelection) -> Void
    let onCancel: () -> Void

    private var canConfirm: Bool {
        model.selection.canConfirm && (!requiresChange || model.isChanged)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                TextField("Filter", text: $model.query)
                    .textFieldStyle(.roundedBorder)
                Button("Select All") { model.selectVisible() }
                Button("Select None") { model.deselectVisible() }
            }

            FileOutline(model: model)

            HStack {
                Text(summary)
                    .foregroundStyle(.secondary)
                Spacer()
                Button(requiresChange ? "Revert" : "Cancel", role: .cancel) {
                    model.revert()
                    onCancel()
                }
                .disabled(requiresChange && !model.isChanged)
                Button(confirmTitle) { onConfirm(model.selection) }
                    .keyboardShortcut(.defaultAction)
                    .disabled(!canConfirm)
            }
        }
    }

    private var summary: String {
        let selection = model.selection
        let selected = selection.selectedSize.formatted(.byteCount(style: .file))
        let total = selection.totalSize.formatted(.byteCount(style: .file))

        return "\(selection.selectedCount) of \(selection.files.count) files · \(selected) of \(total)"
    }
}
