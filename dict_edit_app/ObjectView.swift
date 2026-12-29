import SwiftUI

struct ObjectAddButton: View {
    let row: DictRow
    let aiHelpMode: Bool
    let layout: LayoutHintStore
    let onAdd: (String) -> Void

    var body: some View {
        NodeAddMenu(help: "Add member to \(row.helpLabel)") { onAdd($0) }
            .aiDraggable(row, "addButton", layout: layout, enabled: aiHelpMode)
    }
}
