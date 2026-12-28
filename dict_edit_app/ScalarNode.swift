import SwiftUI

final class ScalarNode {
    static func iconAndText(_ generic: rfl.Generic) -> (icon: String, text: String)? {
        if let value = vops.Dict.getString(generic).value {
            return ("textformat", String(value))
        }
        if let value = vops.Dict.getNum(generic).value {
            return ("number", String(value))
        }
        if let value = vops.Dict.getBool(generic).value {
            return ("checkmark.seal", value ? "true" : "false")
        }
        if let value = vops.Dict.getDouble(generic).value {
            return ("number.circle", String(value))
        }
        return nil
    }

    static func makeElement(type: String) -> rfl.Generic? {
        switch type {
        case "string": return dictString(std.string(""))
        case "bool": return dictBool(false)
        case "number": return dictNumber(0)
        case "double": return dictDouble(0.0)
        default: return nil
        }
    }

    static func isValidNumericDraft(_ text: String, isFloating: Bool) -> Bool {
        var chars = Array(text)
        if let first = chars.first, first == "-" || first == "+" {
            chars.removeFirst()
        }
        if isFloating, let dot = chars.firstIndex(of: ".") {
            let before = chars[..<dot]
            let after = chars[chars.index(after: dot)...]
            return before.allSatisfy { $0 >= "0" && $0 <= "9" }
                && after.allSatisfy { $0 >= "0" && $0 <= "9" }
        }
        return chars.allSatisfy { $0 >= "0" && $0 <= "9" }
    }

    static func newValue(from text: String, icon: String) -> rfl.Generic? {
        switch icon {
        case "textformat": return dictString(std.string(text))
        case "number":
            guard let number = Int64(text) else { return nil }
            return dictNumber(number)
        case "checkmark.seal":
            guard text == "true" || text == "false" else { return nil }
            return dictBool(text == "true")
        case "number.circle":
            guard let number = Double(text) else { return nil }
            return dictDouble(number)
        default: return nil
        }
    }

    static func commit(root: rfl.Generic, row: DictRow, text: String) -> rfl.Generic? {
        guard let icon = row.valueIcon, text != row.valueText,
              let newValue = newValue(from: text, icon: icon) else { return nil }
        return vops.Dict.set_at_pointer(root, std.string(NodePaths.pointer(for: row.id)), newValue).value
    }

    static func iconHelp(_ icon: String) -> String {
        switch icon {
        case "textformat": return "String value"
        case "number.circle": return "Double value"
        case "number": return "Numeric value"
        default: return "Boolean value"
        }
    }
}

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
                }
            }
        }
    }
}
