import SwiftUI

struct ScalarValueView: View {
    let row: DictRow
    @Binding var draft: String
    let font: Font
    let aiHelpMode: Bool
    let layout: LayoutHintStore
    let onToggleBool: () -> Void

    private func drag<Content: View>(_ row: DictRow, _ kind: String, @ViewBuilder content: () -> Content) -> some View {
        content().aiDraggable(row, kind, layout: layout, enabled: aiHelpMode)
    }

    var body: some View {
        if let valueText = row.valueText {
            if row.valueIcon == "checkmark.seal" {
                drag(row, "boolValue") {
                    Button {
                        onToggleBool()
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: valueText == "true" ? "checkmark.square.fill" : "square")
                                .font(.system(size: 12))
                                .foregroundStyle(.secondary)
                            Text(valueText)
                                .font(font)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .buttonStyle(.glass)
                    .controlSize(.small)
                    .help("Toggle boolean value")
                }
            } else if row.valueIcon != nil {
                drag(row, "value") {
                    TextField("", text: $draft)
                        .font(font)
                        .textFieldStyle(.plain)
                        .foregroundStyle(.secondary)
                        .fixedSize()
                }
            } else {
                drag(row, "emptyObjectValue") {
                    Text(valueText)
                        .font(font)
                        .foregroundStyle(.secondary)
                        .padding(.leading, 22)
                }
            }
        }
    }
}
