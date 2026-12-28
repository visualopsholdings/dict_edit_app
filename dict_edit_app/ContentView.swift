import SwiftUI

struct ContentView: View {
    @Binding var document: TextFile
    let fileURL: URL?

    @State private var object = DictObjectOptional()
    @State private var root: rfl.Generic?
    @State private var keyDrafts: [String: String] = [:]
    @State private var valueDrafts: [String: String] = [:]
    @State private var isDirty = false
    @State private var pendingDelete: DictRow?
    @State private var skipDeleteConfirmation = false
    @AppStorage("confirmDeleteGroupItems") private var confirmDeleteGroupItems = true
    @State private var expandedPaths: Set<[String]> = []
    @State private var isMonospaced = false
    @State private var fontSize: CGFloat = 16
    @AppStorage("editorFontSize") private var storedFontSize: Double = 16
    @State private var aiHelpMode = false
    @StateObject private var layout = LayoutHintStore()
    @Environment(\.openDocument) private var openDocument
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase

    private var rows: [DictRow] {
        var result: [DictRow] = []
        collectRows(node: .object(object), path: [], indent: 0, expandedPaths: expandedPaths, into: &result)
        return result
    }

    private var editorFont: Font {
        isMonospaced ? .system(size: fontSize, design: .monospaced) : .system(size: fontSize)
    }

    private func expandAll() {
        var paths: Set<[String]> = []
        NodeClassifier.allExpandablePaths(node: .object(object), path: [], into: &paths)
        expandedPaths = paths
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
        let id = NodePaths.draftID(row.id)
        return Binding(
            get: { self.keyDrafts[id] ?? row.label },
            set: { self.keyDrafts[id] = $0 }
        )
    }

    private func valueBinding(for row: DictRow) -> Binding<String> {
        let id = NodePaths.draftID(row.id)
        return Binding(
            get: { self.valueDrafts[id] ?? row.valueText ?? "" },
            set: { newValue in
                if let icon = row.valueIcon,
                   icon == "number" || icon == "number.circle",
                   !ScalarNode.isValidNumericDraft(newValue, isFloating: icon == "number.circle") {
                    return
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

    private func addElement(to row: DictRow, type: String) {
        guard let root, let updated = VectorNode.addElement(root: root, row: row, type: type) else { return }
        replaceRoot(updated)
    }

    private func addMember(to row: DictRow, type: String) {
        guard let root, let updated = ObjectNode.addMember(root: root, path: row.id, type: type) else { return }
        replaceRoot(updated)
        expandedPaths.insert(row.id)
    }

    private func requestDelete(_ row: DictRow) {
        if row.node?.hasSubItems == true, confirmDeleteGroupItems {
            skipDeleteConfirmation = false
            pendingDelete = row
        } else {
            deleteRow(row)
        }
    }

    private func deleteRow(_ row: DictRow) {
        guard let root else { return }
        let updated: rfl.Generic?
        if let last = row.id.last, last.hasPrefix("["), last.hasSuffix("]"),
           let index = Int(last.dropFirst().dropLast()) {
            updated = VectorNode.removeElement(root: root, parentPath: Array(row.id.dropLast()), index: index)
        } else if !row.id.isEmpty {
            updated = ObjectNode.removeKey(root: root, parentPath: Array(row.id.dropLast()), key: row.id[row.id.count - 1])
        } else {
            return
        }
        guard let updated else { return }
        replaceRoot(updated)
        let id = NodePaths.draftID(row.id)
        keyDrafts = keyDrafts.filter { $0.key != id && !$0.key.hasPrefix(id + "\u{1}") }
        valueDrafts = valueDrafts.filter { $0.key != id && !$0.key.hasPrefix(id + "\u{1}") }
        expandedPaths = expandedPaths.filter { !$0.starts(with: row.id) }
    }

    private func commitKey(for row: DictRow, text: String) {
        guard !text.isEmpty, text != row.label, !row.id.isEmpty, let root else { return }
        let parentPath = Array(row.id.dropLast())
        let oldKey = row.id[row.id.count - 1]
        guard let updated = ObjectNode.renameKey(root: root, parentPath: parentPath, oldKey: oldKey, newKey: text) else { return }
        replaceRoot(updated)
        keyDrafts.removeValue(forKey: NodePaths.draftID(row.id))
        keyDrafts[NodePaths.draftID(parentPath + [text])] = text
        expandedPaths = Set(expandedPaths.map { path in
            path.starts(with: row.id) ? parentPath + [text] + path.dropFirst(row.id.count) : path
        })
    }

    private func commitValue(for row: DictRow, text: String) {
        guard let root, let updated = ScalarNode.commit(root: root, row: row, text: text) else { return }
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
        .sheet(isPresented: Binding(
            get: { pendingDelete != nil },
            set: { if !$0 { pendingDelete = nil; skipDeleteConfirmation = false } }
        )) {
            VStack(alignment: .leading, spacing: 16) {
                Text("Delete \(pendingDelete?.helpLabel ?? "")?")
                    .font(.headline)
                Text("This item and all of its sub-items will be removed.")
                    .foregroundStyle(.secondary)
                Toggle("I want to be reckless", isOn: $skipDeleteConfirmation)
                HStack {
                    Spacer()
                    Button("Cancel", role: .cancel) {
                        pendingDelete = nil
                        skipDeleteConfirmation = false
                    }
                    .buttonStyle(.glass)
                    Button("Delete", role: .destructive) {
                        if skipDeleteConfirmation {
                            confirmDeleteGroupItems = false
                        }
                        if let row = pendingDelete {
                            deleteRow(row)
                        }
                        pendingDelete = nil
                        skipDeleteConfirmation = false
                    }
                    .buttonStyle(.glassProminent)
                    .tint(.red)
                }
            }
            .padding(20)
            .frame(width: 360)
        }
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                Button {
                    saveInMemory()
                } label: {
                    Label("Save", systemImage: "square.and.arrow.down")
                }
                .buttonStyle(.glass)
                .disabled(!isDirty)
                Button {
                    expandAll()
                } label: {
                    Label("Expand All", systemImage: "arrowtriangle.down.square")
                }
                .buttonStyle(.glass)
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
                .buttonStyle(.glass)
                Toggle(isOn: $isMonospaced) {
                    Label("Monospaced", systemImage: "chevron.left.forwardslash.chevron.right")
                }
                .toggleStyle(.button)
                .buttonStyle(.glass)
                Toggle(isOn: $aiHelpMode) {
                    Label("AI Help Mode", systemImage: "sparkles")
                }
                .toggleStyle(.button)
                .buttonStyle(.glass)
            }
        }
    }

    private var editor: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                ForEach(rows) { row in
                    HStack(alignment: .center, spacing: 8) {
                        if let leadingIsSquare = row.leadingIconIsSquare, let leadingPath = row.leadingCollapsePath {
                            aiDraggable(row, "leadingCollapse") {
                                Button {
                                    expandedPaths.remove(leadingPath)
                                } label: {
                                    Image(systemName: leadingIsSquare ? "chevron.down.square" : "chevron.down.circle")
                                        .font(.system(size: 14))
                                }
                                .buttonStyle(.glass)
                                .controlSize(.small)
                                .help("Collapse vector element")
                            }
                        }

                        if row.node != nil {
                            aiDraggable(row, "expandButton") {
                                Button {
                                    if row.isExpanded {
                                        expandedPaths.remove(row.id)
                                    } else {
                                        expandedPaths.insert(row.id)
                                    }
                                } label: {
                                    let shape = row.buttonIsSquare ? "square" : "circle"
                                    let chevron = row.isExpanded ? "chevron.down" : "chevron.right"
                                    Image(systemName: "\(chevron).\(shape)")
                                        .font(.system(size: 14))
                                }
                                .buttonStyle(.glass)
                                .controlSize(.small)
                                .help(row.isExpanded ? "Collapse \(row.helpLabel)" : "Expand \(row.helpLabel)")
                            }
                        } else if let valueIcon = row.valueIcon {
                            aiDraggable(row, "valueIcon") {
                                Image(systemName: valueIcon)
                                    .font(.system(size: 10))
                                    .foregroundStyle(.secondary)
                                    .frame(width: 16, height: 16)
                                    .help(ScalarNode.iconHelp(valueIcon))
                            }
                        }

                        if !row.label.isEmpty {
                            aiDraggable(row, "key") {
                                TextField("", text: keyBinding(for: row), onCommit: {
                                    commitKey(for: row, text: keyDrafts[NodePaths.draftID(row.id)] ?? row.label)
                                })
                                .font(editorFont)
                                .textFieldStyle(.plain)
                                .foregroundStyle(.blue)
                                .fixedSize()
                                .padding(.leading, row.valueIcon == nil ? 0 : 22)
                            }
                        }

                        ScalarValueView(
                            row: row,
                            draft: valueBinding(for: row),
                            font: editorFont,
                            aiHelpMode: aiHelpMode,
                            layout: layout
                        ) {
                            toggleBool(for: row)
                        }

                        Spacer(minLength: 0)

                        if !row.label.isEmpty, case .vector = row.node {
                            aiDraggable(row, "addButton") {
                                NodeAddMenu(help: "Add element to \(row.helpLabel)") { addElement(to: row, type: $0) }
                            }
                        } else if !row.label.isEmpty, isObjectRow(row) {
                            aiDraggable(row, "addButton") {
                                NodeAddMenu(help: "Add member to \(row.helpLabel)") { addMember(to: row, type: $0) }
                            }
                        }

                        aiDraggable(row, "deleteButton") {
                            Button(role: .destructive) {
                                requestDelete(row)
                            } label: {
                                Image(systemName: "minus")
                            }
                            .buttonStyle(.glass)
                            .controlSize(.small)
                            .help("Delete \(row.helpLabel)")
                        }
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

    private func isObjectRow(_ row: DictRow) -> Bool {
        if row.valueText == "{}" { return true }
        if case .object = row.node { return true }
        return false
    }

    private func aiDraggable<Content: View>(_ row: DictRow, _ kind: String, @ViewBuilder content: () -> Content) -> some View {
        content().aiDraggable(row, kind, layout: layout, enabled: aiHelpMode)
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
