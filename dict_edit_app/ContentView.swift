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
        let node: DictNode?
        let isExpanded: Bool
    }

    private var rows: [DictRow] {
        func collect(node: DictNode?, path: [String], indent: Int, into result: inout [DictRow]) {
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
                    let expanded = childNode != nil && expandedPaths.contains(childPath)
                    result.append(DictRow(
                        id: childPath,
                        label: key,
                        helpLabel: key,
                        indent: indent,
                        buttonIsSquare: childNode?.isVector ?? false,
                        node: childNode,
                        isExpanded: expanded
                    ))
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
                    result.append(DictRow(
                        id: childPath,
                        label: part,
                        helpLabel: part,
                        indent: indent,
                        buttonIsSquare: childNode?.isVector ?? false,
                        node: childNode,
                        isExpanded: expanded
                    ))
                    if expanded {
                        collect(node: childNode, path: childPath, indent: indent + 1, into: &result)
                    }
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
                                        .frame(width: 7, height: 7)
                                        .padding(5)
                                        .contentShape(Rectangle())
                                } else {
                                    Circle()
                                        .fill(fill)
                                        .frame(width: 6, height: 6)
                                        .padding(5)
                                        .contentShape(Circle())
                                }
                            }
                        }
                        .buttonStyle(.plain)
                        .disabled(row.node == nil)
                        .help(row.node == nil ? "\(row.helpLabel) has no sub-nodes" : (row.isExpanded ? "Collapse \(row.helpLabel)" : "Expand \(row.helpLabel)"))

                        Text(row.label)
                            .font(editorFont)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .padding(.leading, 12 + CGFloat(row.indent) * 20)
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
