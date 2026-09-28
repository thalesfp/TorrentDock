import AppKit
import Core
import SwiftUI

struct FileOutline: NSViewRepresentable {
    let model: FileSelectionModel

    func makeCoordinator() -> Coordinator {
        Coordinator(model: model)
    }

    func makeNSView(context: Context) -> NSScrollView {
        let outline = ToggleOutlineView()
        outline.onToggle = { [coordinator = context.coordinator] in coordinator.toggleSelectedRows() }

        let name = NSTableColumn(identifier: Coordinator.nameColumn)
        name.title = "Name"
        name.resizingMask = .autoresizingMask
        let size = NSTableColumn(identifier: Coordinator.sizeColumn)
        size.title = "Size"
        size.width = 90
        size.resizingMask = []
        outline.addTableColumn(name)
        outline.addTableColumn(size)
        outline.outlineTableColumn = name
        outline.columnAutoresizingStyle = .firstColumnOnlyAutoresizingStyle
        outline.rowHeight = 22
        outline.style = .fullWidth
        outline.allowsMultipleSelection = true
        outline.dataSource = context.coordinator
        outline.delegate = context.coordinator

        let scroll = NSScrollView()
        scroll.documentView = outline
        scroll.hasVerticalScroller = true
        scroll.borderType = .bezelBorder

        context.coordinator.outline = outline
        context.coordinator.sync()
        return scroll
    }

    func updateNSView(_ view: NSScrollView, context: Context) {
        context.coordinator.sync()
    }

    @MainActor
    final class Coordinator: NSObject, NSOutlineViewDataSource, NSOutlineViewDelegate {
        static let nameColumn = NSUserInterfaceItemIdentifier("name")
        static let sizeColumn = NSUserInterfaceItemIdentifier("size")
        private static let expandAllLimit = 2000

        weak var outline: NSOutlineView?
        private let model: FileSelectionModel
        private var roots: [Item] = []
        private var loadedFilter = -1
        private var loadedSelection = -1

        init(model: FileSelectionModel) {
            self.model = model
        }

        func sync() {
            let filter = model.filterGeneration
            let selection = model.selectionGeneration

            if filter != loadedFilter {
                reloadAll()
            } else if selection != loadedSelection {
                refreshVisibleRows()
            }

            loadedFilter = filter
            loadedSelection = selection
        }

        func toggleSelectedRows() {
            guard let outline else { return }

            let nodes = outline.selectedRowIndexes.compactMap { (outline.item(atRow: $0) as? Item)?.node }
            for node in nodes {
                model.toggle(node)
            }
        }

        private func reloadAll() {
            guard let outline else { return }

            roots = model.visible.map(Item.init)
            outline.reloadData()

            let fileCount = model.visible.reduce(0) { $0 + $1.fileIndices.count }
            if !model.query.isEmpty, fileCount <= Self.expandAllLimit {
                outline.expandItem(nil, expandChildren: true)
            } else if roots.count == 1 {
                outline.expandItem(roots[0])
            }
        }

        private func refreshVisibleRows() {
            guard let outline else { return }

            let rows = outline.rows(in: outline.visibleRect)
            guard rows.length > 0 else { return }

            outline.reloadData(forRowIndexes: IndexSet(integersIn: rows.location..<(rows.location + rows.length)), columnIndexes: [0])
        }

        @objc private func checkboxClicked(_ sender: NSButton) {
            guard let outline, let item = outline.item(atRow: outline.row(for: sender)) as? Item else { return }

            model.toggle(item.node)
        }

        func outlineView(_ outlineView: NSOutlineView, numberOfChildrenOfItem item: Any?) -> Int {
            guard let item = item as? Item else { return roots.count }

            return item.children.count
        }

        func outlineView(_ outlineView: NSOutlineView, child index: Int, ofItem item: Any?) -> Any {
            guard let item = item as? Item else { return roots[index] }

            return item.children[index]
        }

        func outlineView(_ outlineView: NSOutlineView, isItemExpandable item: Any) -> Bool {
            (item as? Item)?.node.children != nil
        }

        func outlineView(_ outlineView: NSOutlineView, viewFor tableColumn: NSTableColumn?, item: Any) -> NSView? {
            guard let node = (item as? Item)?.node else { return nil }

            if tableColumn?.identifier == Self.sizeColumn {
                let label = outlineView.makeView(withIdentifier: Self.sizeColumn, owner: nil) as? NSTextField ?? Self.sizeLabel()
                label.stringValue = node.size.formatted(.byteCount(style: .file))
                return label
            }

            let cell = outlineView.makeView(withIdentifier: Self.nameColumn, owner: nil) as? FileCell ?? FileCell(target: self, action: #selector(checkboxClicked(_:)))
            cell.configure(node: node, state: model.selection.state(of: node))
            return cell
        }

        private static func sizeLabel() -> NSTextField {
            let label = NSTextField(labelWithString: "")
            label.identifier = sizeColumn
            label.alignment = .right
            label.textColor = .secondaryLabelColor
            label.font = .monospacedDigitSystemFont(ofSize: NSFont.systemFontSize, weight: .regular)
            return label
        }
    }

    final class Item {
        let node: FileNode
        lazy var children: [Item] = (node.children ?? []).map(Item.init)

        init(_ node: FileNode) {
            self.node = node
        }
    }
}

private final class ToggleOutlineView: NSOutlineView {
    var onToggle: (() -> Void)?

    override func keyDown(with event: NSEvent) {
        if event.charactersIgnoringModifiers == " " {
            onToggle?()
        } else {
            super.keyDown(with: event)
        }
    }
}

private final class FileCell: NSTableCellView {
    private let checkbox = NSButton(checkboxWithTitle: "", target: nil, action: nil)
    private let icon = NSImageView()
    private let label = NSTextField(labelWithString: "")

    init(target: AnyObject, action: Selector) {
        super.init(frame: .zero)
        identifier = FileOutline.Coordinator.nameColumn

        checkbox.allowsMixedState = true
        checkbox.target = target
        checkbox.action = action
        label.lineBreakMode = .byTruncatingMiddle
        label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        icon.contentTintColor = .secondaryLabelColor

        let stack = NSStackView(views: [checkbox, icon, label])
        stack.spacing = 6
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: leadingAnchor),
            stack.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor),
            stack.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    func configure(node: FileNode, state: CheckState) {
        label.stringValue = node.name
        icon.image = NSImage(systemSymbolName: node.children == nil ? "doc" : "folder", accessibilityDescription: nil)
        checkbox.state = switch state {
        case .on: .on
        case .off: .off
        case .mixed: .mixed
        }
    }
}
