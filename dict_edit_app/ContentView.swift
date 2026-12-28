import SwiftUI

struct ContentView: View {
    @Binding var document: TextFile
    let fileURL: URL?

    @State private var object = DictObjectOptional()
    @State private var root: rfl.Generic?
    @State private var keyDrafts: [String: String] = [:]
    @State private var valueDrafts: [String: String] = [:]
    @State private var isDirty = false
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

    private func draftID(_ path: [String]) -> String {
        path.joined(separator: "\u{1}")
    }

    private func pointer(for path: [String]) -> String {
        path.map { component in
            let raw = component.hasPrefix("[") && component.hasSuffix("]")
                ? String(component.dropFirst().dropLast())
                : component
            let escaped = raw.replacingOccurrences(of: "~", with: "~0").replacingOccurrences(of: "/", with: "~1")
            return "/" + escaped
        }.joined()
    }

    private func replaceRoot(_ newRoot: rfl.Generic) {
        root = newRoot
        object = vops.Dict.getObject(newRoot)
        let text = String(vops.Dict.toString(newRoot, true, std.string(".json")))
        DocumentMemory.shared.setText(text, for: document.id)
        isDirty = true
        DocumentMemory.shared.setDirty(true, for: document.id) {
            self.confirmClose()
        }
    }

    private func saveInMemory() {
        guard let fileURL else { return }
        let text = DocumentMemory.shared.text(for: document.id, fallback: document.text)
        do {
            try Data(text.utf8).write(to: fileURL, options: .atomic)
            document.text = text
            DocumentMemory.shared.clear(for: document.id)
            isDirty = false
        } catch {
            let alert = NSAlert(error: error)
            alert.messageText = "Could not save"
            alert.runModal()
        }
    }

    private func discardInMemory() {
        if let fileURL, let parsed = vops.Dict.parseFile(std.string(fileURL.path), false).value {
            root = parsed
            object = vops.Dict.getObject(parsed)
        }
        DocumentMemory.shared.clear(for: document.id)
        isDirty = false
        keyDrafts = [:]
        valueDrafts = [:]
    }

    private func confirmClose() -> Bool {
        guard isDirty, let fileURL else { return true }
        let alert = NSAlert()
        alert.messageText = "Save changes?"
        alert.informativeText = "Do you want to save the changes to \(fileURL.lastPathComponent)?"
        alert.addButton(withTitle: "Save")
        alert.addButton(withTitle: "Don't Save")
        alert.addButton(withTitle: "Cancel")
        switch alert.runModal() {
        case .alertFirstButtonReturn:
            saveInMemory()
            return true
        case .alertSecondButtonReturn:
            discardInMemory()
            return true
        default:
            DocumentMemory.shared.cancelAll()
            return false
        }
    }

    private func installClosePrompt() {
        #if canImport(AppKit)
        DispatchQueue.main.async {
            guard let window = NSApp.orderedWindows.first(where: { $0.title == self.fileURL?.lastPathComponent }) ?? NSApp.keyWindow else { return }
            ClosePromptDelegate.attach(to: window, handler: { self.confirmClose() })
        }
        #endif
    }

    private func keyBinding(for row: DictRow) -> Binding<String> {
        let id = draftID(row.id)
        return Binding(
            get: { self.keyDrafts[id] ?? row.label },
            set: { self.keyDrafts[id] = $0 }
        )
    }

    private func isValidNumericDraft(_ text: String, isFloating: Bool) -> Bool {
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

    private func valueBinding(for row: DictRow) -> Binding<String> {
        let id = draftID(row.id)
        return Binding(
            get: { self.valueDrafts[id] ?? row.valueText ?? "" },
            set: { newValue in
                if row.valueIcon == "number" || row.valueIcon == "number.circle" {
                    guard self.isValidNumericDraft(newValue, isFloating: row.valueIcon == "number.circle") else { return }
                }
                self.valueDrafts[id] = newValue
                self.commitValue(for: row, text: newValue)
            }
        )
    }

    private func toggleBool(for row: DictRow) {
        guard row.valueIcon == "checkmark.seal" else { return }
        commitValue(for: row, text: row.valueText == "true" ? "false" : "true")
    }

    private func makeElement(type: String) -> rfl.Generic? {
        switch type {
        case "object": return dictEmptyObject()
        case "vector": return dictEmptyVector()
        case "string": return dictString(std.string(""))
        case "bool": return dictBool(false)
        case "number": return dictNumber(0)
        case "double": return dictDouble(0.0)
        default: return nil
        }
    }

    private func addElement(to row: DictRow, type: String) {
        guard case .vector = row.node, let root, let element = makeElement(type: type) else { return }
        let path = pointer(for: row.id)
        guard let existing = vops.Dict.find_pointer(root, std.string(path)).value,
              let vector = vops.Dict.getVector(existing).value else { return }
        guard let updated = vops.Dict.set_at_pointer(root, std.string(path), dictAppend(vector, element)).value else { return }
        replaceRoot(updated)
    }

    private func addMember(to row: DictRow, type: String) {
        guard row.valueText == "{}", let root, let element = makeElement(type: type) else { return }
        let path = pointer(for: row.id)
        guard let existing = vops.Dict.find_pointer(root, std.string(path)).value,
              let object = vops.Dict.getObject(existing).value else { return }
        let member = dictInsertMember(object, std.string("name"), element)
        guard let updated = vops.Dict.set_at_pointer(root, std.string(path), dictObject(member)).value else { return }
        replaceRoot(updated)
        expandedPaths.insert(row.id)
    }

    private func addMenu(help: String, onSelect: @escaping (String) -> Void) -> some View {
        Menu {
            Button("object") { onSelect("object") }
            Button("vector") { onSelect("vector") }
            Button("string") { onSelect("string") }
            Button("bool") { onSelect("bool") }
            Button("number") { onSelect("number") }
            Button("double") { onSelect("double") }
        } label: {
            Image(systemName: "plus")
                .font(.system(size: 10))
                .foregroundStyle(.secondary)
                .frame(width: 14, height: 14)
                .contentShape(Rectangle())
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .help(help)
    }

    private func commitKey(for row: DictRow, text: String) {
        guard !text.isEmpty, text != row.label, !row.id.isEmpty, let root else { return }
        let parentPath = Array(row.id.dropLast())
        let oldKey = row.id[row.id.count - 1]
        let parentPointer = pointer(for: parentPath)
        let parentObject: DictObjectOptional = parentPath.isEmpty
            ? vops.Dict.getObject(root)
            : vops.Dict.getObject(vops.Dict.find_pointer(root, std.string(parentPointer)))
        guard let parent = parentObject.value else { return }
        let renamed = dictRenameKey(parent, std.string(oldKey), std.string(text))
        let updated: rfl.Generic? = parentPath.isEmpty
            ? dictObject(renamed)
            : vops.Dict.set_at_pointer(root, std.string(parentPointer), dictObject(renamed)).value
        guard let updated else { return }
        replaceRoot(updated)
        keyDrafts.removeValue(forKey: draftID(row.id))
        keyDrafts[draftID(parentPath + [text])] = text
        expandedPaths = Set(expandedPaths.map { path in
            path.starts(with: row.id) ? parentPath + [text] + path.dropFirst(row.id.count) : path
        })
    }

    private func commitValue(for row: DictRow, text: String) {
        guard text != row.valueText, let root, let icon = row.valueIcon else { return }
        let newValue: rfl.Generic?
        switch icon {
        case "textformat":
            newValue = dictString(std.string(text))
        case "number":
            guard let number = Int64(text) else { return }
            newValue = dictNumber(number)
        case "checkmark.seal":
            guard text == "true" || text == "false" else { return }
            newValue = dictBool(text == "true")
        case "number.circle":
            guard let number = Double(text) else { return }
            newValue = dictDouble(number)
        default:
            return
        }
        guard let newValue,
              let updated = vops.Dict.set_at_pointer(root, std.string(pointer(for: row.id)), newValue).value
        else { return }
        replaceRoot(updated)
    }

    var body: some View {
        VStack(spacing: 0) {
            editor
            Divider()
            statusBar
        }
        .task(id: fileURL) {
            expandedPaths = []
            keyDrafts = [:]
            valueDrafts = [:]
            DocumentMemory.shared.clear(for: document.id)
            isDirty = false
            guard let fileURL else {
                root = nil
                object = DictObjectOptional()
                return
            }
            let parsed = vops.Dict.parseFile(std.string(fileURL.path), false)
            if let generic = parsed.value {
                root = generic
                object = vops.Dict.getObject(generic)
            } else {
                root = nil
                object = DictObjectOptional()
            }
        }
        .onAppear {
            fontSize = CGFloat(storedFontSize)
            installClosePrompt()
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
            DocumentMemory.shared.clear(for: document.id)
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .background {
                OpenDocumentsStore.shared.commit()
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .documentDidSave)) { note in
            if note.object as? UUID == document.id {
                isDirty = false
            }
        }
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                Button {
                    saveInMemory()
                } label: {
                    Label("Save", systemImage: "square.and.arrow.down")
                }
                .disabled(!isDirty)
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
                            TextField("", text: keyBinding(for: row), onCommit: {
                                commitKey(for: row, text: keyDrafts[draftID(row.id)] ?? row.label)
                            })
                            .font(editorFont)
                            .textFieldStyle(.plain)
                            .fixedSize()
                        }

                        if !row.label.isEmpty, case .vector = row.node {
                            addMenu(help: "Add element to \(row.helpLabel)") { addElement(to: row, type: $0) }
                        }

                        if let valueText = row.valueText {
                            if let valueIcon = row.valueIcon {
                                if valueIcon == "checkmark.seal" {
                                    Button {
                                        toggleBool(for: row)
                                    } label: {
                                        HStack(spacing: 4) {
                                            Image(systemName: valueText == "true" ? "checkmark.square.fill" : "square")
                                                .font(.system(size: 12))
                                                .foregroundStyle(.secondary)
                                            Text(valueText)
                                                .font(editorFont)
                                                .foregroundStyle(.secondary)
                                        }
                                    }
                                    .buttonStyle(.plain)
                                    .help("Toggle boolean value")
                                } else {
                                    HStack(spacing: 4) {
                                        Image(systemName: valueIcon)
                                            .font(.system(size: 10))
                                            .foregroundStyle(.secondary)
                                            .help(valueIcon == "textformat" ? "String value" : "Numeric value")
                                        TextField("", text: valueBinding(for: row))
                                            .font(editorFont)
                                            .textFieldStyle(.plain)
                                            .foregroundStyle(.secondary)
                                            .fixedSize()
                                    }
                                }
                            } else {
                                HStack(spacing: 4) {
                                    Text(valueText)
                                        .font(editorFont)
                                        .foregroundStyle(.secondary)
                                    if !row.label.isEmpty {
                                        addMenu(help: "Add member to \(row.helpLabel)") { addMember(to: row, type: $0) }
                                    }
                                }
                            }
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

#if canImport(AppKit)
private var closePromptDelegateKey: UInt8 = 0

private final class ClosePromptDelegate: NSObject, NSWindowDelegate {
    weak var previous: NSWindowDelegate?
    var shouldCloseHandler: (() -> Bool)?

    static func attach(to window: NSWindow, handler: @escaping () -> Bool) {
        let wrapper: ClosePromptDelegate
        if let existing = objc_getAssociatedObject(window, &closePromptDelegateKey) as? ClosePromptDelegate {
            wrapper = existing
        } else {
            wrapper = ClosePromptDelegate()
            wrapper.previous = window.delegate
            objc_setAssociatedObject(window, &closePromptDelegateKey, wrapper, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
            window.delegate = wrapper
        }
        wrapper.shouldCloseHandler = handler
    }

    override func responds(to aSelector: Selector!) -> Bool {
        super.responds(to: aSelector) || (previous?.responds(to: aSelector) ?? false)
    }

    override func forwardingTarget(for aSelector: Selector!) -> Any? {
        previous
    }

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        if let handler = shouldCloseHandler { return handler() }
        return previous?.windowShouldClose?(sender) ?? true
    }
}
#endif

#Preview {
    ContentView(document: .constant(TextFile()), fileURL: nil)
}
