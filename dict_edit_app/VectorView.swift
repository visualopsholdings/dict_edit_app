import SwiftUI

struct VectorAddButton: View {
    let row: DictRow
    let aiHelpMode: Bool
    let layout: LayoutHintStore
    let onAdd: (String) -> Void

    var body: some View {
        content()
            .aiDraggable(row, "addButton", layout: layout, enabled: aiHelpMode)
    }

    private func content() -> some View {
        NodeAddMenu(help: "Add element to \(row.helpLabel)") { onAdd($0) }
    }
}

struct VectorLeadingCollapseButton: View {
    let row: DictRow
    let isSquare: Bool
    let aiHelpMode: Bool
    let layout: LayoutHintStore
    let onCollapse: () -> Void

    var body: some View {
        Button(action: onCollapse) {
            Image(systemName: isSquare ? "chevron.down.square" : "chevron.down.circle")
                .font(.system(size: 14))
        }
        .buttonStyle(.glass)
        .controlSize(.small)
        .help("Collapse vector element")
        .aiDraggable(row, "leadingCollapse", layout: layout, enabled: aiHelpMode)
    }
}
