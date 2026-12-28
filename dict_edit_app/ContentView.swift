import SwiftUI

struct ContentView: View {
    let fileURL: URL?

    @State private var object = DictObjectOptional()
    @State private var expandedPaths: Set<[String]> = []
    @State private var isMonospaced = false
    @State private var fontSize: CGFloat = 16
    @AppStorage("editorFontSize") private var storedFontSize: Double = 16
    @Environment(\.openDocument) private var openDocument
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase

    private enum DictNode {
        case object(DictObjectOptional)
        case vector(DictVectorOptional)

        var isVector: Bool {
            if case .vector = self { return true }
            return false
        }
    }

    private struct DictRow: Identifiable {
        let id: [String]
        let label: String
        let helpLabel: String
        let indent: Int
        let buttonIsSquare: Bool
        let leadingIconIsSquare: Bool?
        let leadingCollapsePath: [String]?
        let node: DictNode?
        let valueIcon: String?
        let valueText: String?
        let isExpanded: Bool

        var leadingPadding: CGFloat {
            12 + CGFloat(indent) * 20 - (leadingIconIsSquare == nil ? 0 : 14)
        }
    }

    private var rows: [DictRow] {
        func scalarValue(_ generic: rfl.Generic) -> (icon: String, text: String)? {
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

        func collect(node: DictNode?, path: [String], indent: Int, into result: inout [DictRow], leading: (isSquare: Bool, collapsePath: [String])? = nil) {
            guard let node else { return }
            var nextLeading = leading
            switch node {
            case .object(let object):
                guard let value = object.value else { return }
                for entry in value {
                    let key = String(entry.first)
                    let childPath = path + [key]
                    let subObject = vops.Dict.getObject(object, std.string(key))
                    let subVector = subObject.value == nil ? vops.Dict.getVector(object, std.string(key)) : DictVectorOptional()
                    let isEmptyObject = subObject.value?.isEmpty == true
                    let childNode: DictNode? = isEmptyObject
                        ? nil
                        : (subObject.value != nil
                            ? .object(subObject)
                            : (subVector.value != nil ? .vector(subVector) : nil))
                    let scalar = childNode == nil
                        ? vops.Dict.getGeneric(object, std.string(key)).value.flatMap { scalarValue($0) }
                        : nil
                    let expanded = childNode != nil && expandedPaths.contains(childPath)
                    result.append(DictRow(
                        id: childPath,
                        label: key,
                        helpLabel: key,
                        indent: indent,
                        buttonIsSquare: childNode?.isVector ?? false,
                        leadingIconIsSquare: nextLeading?.isSquare,
                        leadingCollapsePath: nextLeading?.collapsePath,
                        node: childNode,
                        valueIcon: scalar?.icon,
                        valueText: isEmptyObject ? "{}" : scalar?.text,
                        isExpanded: expanded
                    ))
                    nextLeading = nil
                    if expanded {
                        collect(node: childNode, path: childPath, indent: indent + 1, into: &result)
                    }
                }
            case .vector(let vector):
                guard let elements = vector.value else { return }
                for (index, element) in elements.enumerated() {
                    let part = "[\(index)]"
                    let childPath = path + [part]
                    let subObject = vops.Dict.getObject(element)
                    let subVector = subObject.value == nil ? vops.Dict.getVector(element) : DictVectorOptional()
                    let childNode: DictNode? = subObject.value != nil
                        ? .object(subObject)
                        : (subVector.value != nil ? .vector(subVector) : nil)
                    let expanded = childNode != nil && expandedPaths.contains(childPath)
                    if expanded, let childNode {
                        nextLeading = nil
                        collect(
                            node: childNode,
                            path: childPath,
                            indent: indent + 1,
                            into: &result,
                            leading: (isSquare: childNode.isVector, collapsePath: childPath)
                        )
                        continue
                    }
                    let scalar = childNode == nil ? scalarValue(element) : nil
                    result.append(DictRow(
                        id: childPath,
                        label: "",
                        helpLabel: part,
                        indent: indent,
                        buttonIsSquare: childNode?.isVector ?? false,
                        leadingIconIsSquare: nextLeading?.isSquare,
                        leadingCollapsePath: nextLeading?.collapsePath,
                        node: childNode,
                        valueIcon: scalar?.icon,
                        valueText: scalar?.text,
                        isExpanded: false
                    ))
                    nextLeading = nil
                }
            }
        }

        var result: [DictRow] = []
        collect(node: .object(object), path: [], indent: 0, into: &result)
        return result
    }

    private var editorFont: Font {
        isMonospaced ? .system(size: fontSize, design: .monospaced) : .system(size: fontSize)
    }

    private func expandAll() {
        var paths: Set<[String]> = []
        func collect(node: DictNode?, path: [String]) {
            guard let node else { return }
            switch node {
            case .object(let object):
                guard let value = object.value else { return }
                for entry in value {
                    let key = String(entry.first)
                    let childPath = path + [key]
                    let subObject = vops.Dict.getObject(object, std.string(key))
                    let subVector = subObject.value == nil ? vops.Dict.getVector(object, std.string(key)) : DictVectorOptional()
                    let childNode: DictNode? = subObject.value != nil
                        ? .object(subObject)
                        : (subVector.value != nil ? .vector(subVector) : nil)
                    if childNode != nil {
                        paths.insert(childPath)
                        collect(node: childNode, path: childPath)
                    }
                }
            case .vector(let vector):
                guard let elements = vector.value else { return }
                for (index, element) in elements.enumerated() {
                    let part = "[\(index)]"
                    let childPath = path + [part]
                    let subObject = vops.Dict.getObject(element)
                    let subVector = subObject.value == nil ? vops.Dict.getVector(element) : DictVectorOptional()
                    let childNode: DictNode? = subObject.value != nil
                        ? .object(subObject)
                        : (subVector.value != nil ? .vector(subVector) : nil)
                    if childNode != nil {
                        paths.insert(childPath)
                        collect(node: childNode, path: childPath)
                    }
                }
            }
        }
        collect(node: .object(object), path: [])
        expandedPaths = paths
    }

    var body: some View {
        VStack(spacing: 0) {
            editor
            Divider()
            statusBar
        }
        .task(id: fileURL) {
            expandedPaths = []
            guard let fileURL else {
                object = DictObjectOptional()
                return
            }
            let parsed = vops.Dict.parseFile(std.string(fileURL.path), false)
            if let generic = parsed.value {
                object = vops.Dict.getObject(generic)
            } else {
                object = DictObjectOptional()
            }
        }
        .onAppear {
            fontSize = CGFloat(storedFontSize)
        }
        .onChange(of: fontSize) { _, newValue in
            storedFontSize = Double(newValue)
        }
        .task {
            let restored = await OpenDocumentsStore.shared.restoreIfNeeded(openDocument: openDocument)
            #if canImport(AppKit)
            if restored && fileURL == nil {
                dismiss()
            }
            #endif
        }
        .onAppear {
            if let fileURL {
                OpenDocumentsStore.shared.register(fileURL)
            }
        }
        .onChange(of: fileURL) { oldURL, newURL in
            if let oldURL {
                OpenDocumentsStore.shared.unregister(oldURL)
            }
            if let newURL {
                OpenDocumentsStore.shared.register(newURL)
            }
        }
        .onDisappear {
            if let fileURL {
                OpenDocumentsStore.shared.unregister(fileURL)
            }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .background {
                OpenDocumentsStore.shared.commit()
            }
        }
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                Button {
                    expandAll()
                } label: {
                    Label("Expand All", systemImage: "arrowtriangle.down.square")
                }
                Menu {
                    Button("Smaller") {
                        fontSize = max(10, fontSize - 1)
                    }
                    Button("Larger") {
                        fontSize = min(48, fontSize + 1)
                    }
                    Button("Reset Size") {
                        fontSize = 16
                    }
                } label: {
                    Label("Font Size", systemImage: "textformat.size")
                }
                Toggle(isOn: $isMonospaced) {
                    Label("Monospaced", systemImage: "chevron.left.forwardslash.chevron.right")
                }
            }
        }
    }

    private var editor: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                ForEach(rows) { row in
                    HStack(alignment: .center, spacing: 8) {
                        let fill = row.node == nil ? Color.secondary.opacity(0.25) : Color.secondary
                        if let leadingIsSquare = row.leadingIconIsSquare {
                            Button {
                                if let path = row.leadingCollapsePath {
                                    expandedPaths.remove(path)
                                }
                            } label: {
                                Group {
                                    if leadingIsSquare {
                                        Rectangle()
                                            .fill(Color.secondary)
                                            .frame(width: 10, height: 5)
                                    } else {
                                        Ellipse()
                                            .fill(Color.secondary)
                                            .frame(width: 10, height: 5)
                                    }
                                }
                                .rotationEffect(.degrees(90))
                                .frame(width: 16, height: 16)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .help("Collapse vector element")
                            .padding(.trailing, -10)
                        }
                        Button {
                            if row.isExpanded {
                                expandedPaths.remove(row.id)
                            } else {
                                expandedPaths.insert(row.id)
                            }
                        } label: {
                            Group {
                                if row.buttonIsSquare {
                                    Rectangle()
                                        .fill(fill)
                                        .frame(width: 10, height: 5)
                                } else {
                                    Ellipse()
                                        .fill(fill)
                                        .frame(width: 10, height: 5)
                                }
                            }
                            .rotationEffect(.degrees(row.isExpanded ? 90 : 0))
                            .frame(width: 20, height: 15)
                            .contentShape(Rectangle())
                            .animation(.easeInOut(duration: 0.15), value: row.isExpanded)
                        }
                        .buttonStyle(.plain)
                        .disabled(row.node == nil)
                        .help(row.node == nil ? "\(row.helpLabel) has no sub-nodes" : (row.isExpanded ? "Collapse \(row.helpLabel)" : "Expand \(row.helpLabel)"))

                        if !row.label.isEmpty {
                            Text(row.label)
                                .font(editorFont)
                        }

                        if let valueText = row.valueText {
                            if let valueIcon = row.valueIcon {
                                Image(systemName: valueIcon)
                                    .font(.system(size: 10))
                                    .foregroundStyle(.secondary)
                                    .help(valueIcon == "textformat" ? "String value" : (valueIcon == "checkmark.seal" ? "Boolean value" : "Numeric value"))
                            }
                            Text(valueText)
                                .font(editorFont)
                                .foregroundStyle(.secondary)
                        }

                        Spacer(minLength: 0)
                    }
                    .padding(.leading, row.leadingPadding)
                    .padding(.trailing, 12)
                    .padding(.vertical, 2)
                }
            }
        }
        .textSelection(.enabled)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(editorBackground)
    }

    private var editorBackground: Color {
        #if canImport(AppKit)
        Color(nsColor: .textBackgroundColor)
        #else
        Color(uiColor: .systemBackground)
        #endif
    }

    private var statusBar: some View {
        HStack(spacing: 16) {
            Text("\(rows.count) lines")
            Spacer()
            Text("\(Int(fontSize)) pt")
        }
        .font(.caption)
        .foregroundStyle(.secondary)
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(.bar)
    }
}

#Preview {
    ContentView(fileURL: nil)
}
