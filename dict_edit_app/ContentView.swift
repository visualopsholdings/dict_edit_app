import SwiftUI

struct ContentView: View {
    @Binding var document: TextFile
    let fileURL: URL?

    @State private var object = DictObjectOptional()
    @State private var root: rfl.Generic?
    @State private var keyDrafts: [String: String] = [:]
    @State private var valueDrafts: [String: String] = [:]
    @State private var keyOrders: [String: [String]] = [:]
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
    @State private var undoModel = UndoModel()
    @State private var canUndo = false
    @State private var canRedo = false
    @Environment(\.undoManager) private var undoManager
    @Environment(\.openDocument) private var openDocument
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase

    private var rootNode: DictNode? {
        guard let root else { return nil }
        let obj = vops.Dict.getObject(root)
        if obj.value != nil { return .object(obj) }
        let vec = vops.Dict.getVector(root)
        if vec.value != nil { return .vector(vec) }
        return nil
    }

    private var isEmptyObjectRoot: Bool {
        guard let root, let obj = vops.Dict.getObject(root).value else { return false }
        return obj.isEmpty
    }

    private var isEmptyVectorRoot: Bool {
        guard let root, vops.Dict.getObject(root).value == nil, let vec = vops.Dict.getVector(root).value else { return false }
        return vec.isEmpty
    }

    private var rows: [DictRow] {
        var result: [DictRow] = []
        collectRows(node: rootNode ?? .object(object), path: [], indent: 0, expandedPaths: expandedPaths, keyOrders: keyOrders, into: &result)
        return result
    }

    private var editorFont: Font {
        isMonospaced ? .system(size: fontSize, design: .monospaced) : .system(size: fontSize)
    }

    private func expandAll() {
        var paths: Set<[String]> = []
        NodeClassifier.allExpandablePaths(node: rootNode ?? .object(object), path: [], into: &paths)
        expandedPaths = paths
    }

    private func snapshot() -> UndoModel.Snapshot {
        UndoModel.Snapshot(
            root: root,
            expandedPaths: expandedPaths,
            keyDrafts: keyDrafts,
            valueDrafts: valueDrafts,
            keyOrders: keyOrders,
            isDirty: isDirty
        )
    }

    private func syncUndoState() {
        canUndo = undoManager?.canUndo ?? false
        canRedo = undoManager?.canRedo ?? false
    }

    private func rememberKeyOrder(path: [String], in root: rfl.Generic) {
        guard let parent = NodePaths.parent(in: root, for: path),
              let object = vops.Dict.getObject(parent).value else { return }
        let key = NodePaths.draftID(path)
        guard keyOrders[key] == nil else { return }
        keyOrders[key] = object.map { String($0.first) }
    }

    private func applySnapshot(_ snapshot: UndoModel.Snapshot) {
        root = snapshot.root
        object = snapshot.root.map { vops.Dict.getObject($0) } ?? DictObjectOptional()
        expandedPaths = snapshot.expandedPaths
        keyDrafts = snapshot.keyDrafts
        valueDrafts = snapshot.valueDrafts
        keyOrders = snapshot.keyOrders
        isDirty = snapshot.isDirty
        if let root = snapshot.root {
            let text = String(vops.Dict.toString(root, true, std.string(".json")))
            DocumentMemory.shared.setText(text, for: document.id)
        } else {
            DocumentMemory.shared.clear(for: document.id)
        }
        DocumentMemory.shared.setDirty(isDirty, for: document.id) {
            self.confirmClose()
        }
        syncUndoState()
    }

    private func registerUndo(before: UndoModel.Snapshot, name: String) {
        undoModel.undoManager = undoManager
        undoModel.onRestore = { snapshot in
            applySnapshot(snapshot)
        }
        undoModel.registerUndo(before: before, after: snapshot(), name: name)
        syncUndoState()
    }

    private func replaceRoot(_ newRoot: rfl.Generic, undoName: String? = nil) {
        let before = undoName == nil ? nil : snapshot()
        applyRoot(newRoot)
        if let undoName, let before {
            registerUndo(before: before, name: undoName)
        }
    }

    private func applyRoot(_ newRoot: rfl.Generic) {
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
            DocumentMemory.shared.setDirty(false, for: document.id) { self.confirmClose() }
        } catch {
            let alert = NSAlert(error: error)
            alert.messageText = "Could not save"
            alert.runModal()
        }
    }

    private var testSavePath: String? {
        ProcessInfo.processInfo.environment["DICT_TEST_SAVE_PATH"]
    }

    private func saveTestSnapshot() {
        guard let path = testSavePath else { return }
        let text = DocumentMemory.shared.text(for: document.id, fallback: document.text)
        do {
            try Data(text.utf8).write(to: URL(fileURLWithPath: path), options: .atomic)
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
            keyOrders = NodeClassifier.initialKeyOrders(node: rootNode ?? .object(object))
            var paths: Set<[String]> = []
            NodeClassifier.allExpandablePaths(node: rootNode ?? .object(object), path: [], into: &paths)
            expandedPaths = paths
        } else {
            root = nil
            object = DictObjectOptional()
            keyOrders = [:]
            expandedPaths = []
        }
        DocumentMemory.shared.clear(for: document.id)
        isDirty = false
        keyDrafts = [:]
        valueDrafts = [:]
        undoManager?.removeAllActions()
        syncUndoState()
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
        guard let root,
              let existing = vops.Dict.find_pointer(root, std.string(NodePaths.pointer(for: row.id))).value,
              let vector = vops.Dict.getVector(existing).value,
              let updated = VectorNode.addElement(root: root, row: row, type: type) else { return }
        let newIndex = Int(dictVectorCount(vector))
        replaceRoot(updated, undoName: "Add Element")
        expandedPaths.insert(row.id)
        if type == "object" || type == "vector" {
            expandedPaths.insert(row.id + ["[\(newIndex)]"])
        }
    }

    private func addMember(to row: DictRow, type: String) {
        guard let root, let updated = ObjectNode.addMember(root: root, path: row.id, type: type) else { return }
        rememberKeyOrder(path: row.id, in: root)
        let orderKey = NodePaths.draftID(row.id)
        var addedKey: String?
        if var order = keyOrders[orderKey],
           let parent = NodePaths.parent(in: updated, for: row.id) {
            addedKey = NodeClassifier.objectKeys(vops.Dict.getObject(parent)).first(where: { !order.contains($0) })
            if let addedKey { order.append(addedKey); keyOrders[orderKey] = order }
        }
        replaceRoot(updated, undoName: "Add Member")
        expandedPaths.insert(row.id)
        if let addedKey, type == "object" || type == "vector" {
            expandedPaths.insert(row.id + [addedKey])
        }
    }

    private func clearRoot() {
        let before = snapshot()
        root = nil
        object = DictObjectOptional()
        keyOrders = [:]
        expandedPaths = []
        keyDrafts = [:]
        valueDrafts = [:]
        isDirty = true
        DocumentMemory.shared.setText("", for: document.id)
        DocumentMemory.shared.setDirty(true, for: document.id) { self.confirmClose() }
        registerUndo(before: before, name: "Clear Root")
    }

    private func setRootContainer(type: String) {
        guard let newRoot = NodeFactory.makeElement(type: type) else { return }
        replaceRoot(newRoot, undoName: "Set Root")
        keyOrders = type == "object" ? NodeClassifier.initialKeyOrders(node: .object(vops.Dict.getObject(newRoot))) : [:]
        expandedPaths = (type == "object" || type == "vector") ? [[]] : []
    }

    private func addMemberToRoot(type: String) {
        guard let root else { return }
        guard let updated = ObjectNode.addMember(root: root, path: [], type: type) else { return }
        rememberKeyOrder(path: [], in: root)
        let orderKey = NodePaths.draftID([])
        if var order = keyOrders[orderKey],
           let parent = NodePaths.parent(in: updated, for: []) {
            let newKey = NodeClassifier.objectKeys(vops.Dict.getObject(parent)).first(where: { !order.contains($0) })
            if let newKey { order.append(newKey); keyOrders[orderKey] = order }
        } else if keyOrders[orderKey] == nil,
                  let parent = NodePaths.parent(in: updated, for: []) {
            keyOrders[orderKey] = NodeClassifier.objectKeys(vops.Dict.getObject(parent))
        }
        replaceRoot(updated, undoName: "Add Root Member")
        expandedPaths.insert([])
    }

    private func addElementToRoot(type: String) {
        guard let root, let vector = vops.Dict.getVector(root).value,
              let element = NodeFactory.makeElement(type: type) else { return }
        let updated = dictAppend(vector, element)
        replaceRoot(updated, undoName: "Add Element")
        expandedPaths.insert([])
        if type == "object" || type == "vector" {
            let newIndex = Int(dictVectorCount(vector))
            expandedPaths.insert(["[\(newIndex)]"])
        }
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
        let parentPath = Array(row.id.dropLast())
        if !row.id.isEmpty, let last = row.id.last, !(last.hasPrefix("[") && last.hasSuffix("]")) {
            rememberKeyOrder(path: parentPath, in: root)
        }
        let updated: rfl.Generic?
        if let last = row.id.last, last.hasPrefix("["), last.hasSuffix("]"),
           let index = Int(last.dropFirst().dropLast()) {
            updated = VectorNode.removeElement(root: root, parentPath: parentPath, index: index)
        } else if !row.id.isEmpty {
            let key = row.id[row.id.count - 1]
            updated = ObjectNode.removeKey(root: root, parentPath: parentPath, key: key)
        } else {
            return
        }
        guard let updated else { return }
        if !row.id.isEmpty, let last = row.id.last, !(last.hasPrefix("[") && last.hasSuffix("]")) {
            let key = row.id[row.id.count - 1]
            let parentOrderKey = NodePaths.draftID(parentPath)
            keyOrders[parentOrderKey] = (keyOrders[parentOrderKey] ?? []).filter { $0 != key }
        }
        replaceRoot(updated, undoName: "Delete Item")
        let id = NodePaths.draftID(row.id)
        keyDrafts = keyDrafts.filter { $0.key != id && !$0.key.hasPrefix(id + "\u{1}") }
        valueDrafts = valueDrafts.filter { $0.key != id && !$0.key.hasPrefix(id + "\u{1}") }
        expandedPaths = expandedPaths.filter { !$0.starts(with: row.id) }
        keyOrders = keyOrders.filter { !$0.key.hasPrefix(id == "" ? "\u{0}" : id) }
    }

    private func commitKey(for row: DictRow, text: String) {
        let oldID = NodePaths.draftID(row.id)
        keyDrafts.removeValue(forKey: oldID)
        guard !text.isEmpty, text != row.label, !row.id.isEmpty, let root else { return }
        let parentPath = Array(row.id.dropLast())
        let oldKey = row.id[row.id.count - 1]
        rememberKeyOrder(path: parentPath, in: root)
        guard let updated = ObjectNode.renameKey(root: root, parentPath: parentPath, oldKey: oldKey, newKey: text) else { return }

        let before = UndoModel.Snapshot(root: self.root, expandedPaths: expandedPaths, keyDrafts: keyDrafts, valueDrafts: valueDrafts, keyOrders: keyOrders, isDirty: isDirty)

        applyRoot(updated)
        let parentOrderKey = NodePaths.draftID(parentPath)
        keyOrders[parentOrderKey] = (keyOrders[parentOrderKey] ?? []).map { $0 == oldKey ? text : $0 }
        keyOrders = Dictionary(uniqueKeysWithValues: keyOrders.map { key, value in
            let prefix = oldID + "\u{1}"
            if key == oldID { return (NodePaths.draftID(parentPath + [text]), value) }
            if key.hasPrefix(prefix) { return (NodePaths.draftID(parentPath + [text]) + String(key.dropFirst(oldID.count)), value) }
            return (key, value)
        })
        expandedPaths = Set(expandedPaths.map { path in
            path.starts(with: row.id) ? parentPath + [text] + path.dropFirst(row.id.count) : path
        })
        registerUndo(before: before, name: "Rename Key")
    }

    private func commitValue(for row: DictRow, text: String) {
        let id = NodePaths.draftID(row.id)
        valueDrafts.removeValue(forKey: id)
        guard let root, let updated = ScalarNode.commit(root: root, row: row, text: text) else { return }
        let before = UndoModel.Snapshot(root: self.root, expandedPaths: expandedPaths, keyDrafts: keyDrafts, valueDrafts: valueDrafts, keyOrders: keyOrders, isDirty: isDirty)

        applyRoot(updated)
        registerUndo(before: before, name: "Edit Value")
    }

    private func commitRootScalar(text: String) {
        guard let root, let icon = ScalarNode.iconAndText(root)?.icon,
              let newRoot = ScalarNode.newValue(from: text, icon: icon) else { return }
        let before = snapshot()
        replaceRoot(newRoot)
        registerUndo(before: before, name: "Edit Root Value")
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
            keyOrders = [:]
            undoManager?.removeAllActions()
            syncUndoState()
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
                keyOrders = NodeClassifier.initialKeyOrders(node: rootNode ?? .object(object))
                var paths: Set<[String]> = []
                NodeClassifier.allExpandablePaths(node: rootNode ?? .object(object), path: [], into: &paths)
                expandedPaths = paths
            } else {
                root = nil
                object = DictObjectOptional()
            }
        }
        .onAppear {
            fontSize = CGFloat(storedFontSize)
            installClosePrompt()
            undoModel.undoManager = undoManager
            undoModel.onRestore = { snapshot in
                applySnapshot(snapshot)
            }
            syncUndoState()
        }
        .onChange(of: undoManager) { _, newValue in
            undoModel.undoManager = newValue
            syncUndoState()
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
                    undoManager?.undo()
                    syncUndoState()
                } label: {
                    Label("Undo", systemImage: "arrow.uturn.backward")
                }
                .buttonStyle(.glass)
                .disabled(!canUndo)
                Button {
                    undoManager?.redo()
                    syncUndoState()
                } label: {
                    Label("Redo", systemImage: "arrow.uturn.forward")
                }
                .buttonStyle(.glass)
                .disabled(!canRedo)
                Button {
                    saveInMemory()
                } label: {
                    Label("Save", systemImage: "square.and.arrow.down")
                }
                .buttonStyle(.glass)
                .disabled(!isDirty)
                if testSavePath != nil {
                    Button {
                        saveTestSnapshot()
                    } label: {
                        Label("Save Test Snapshot", systemImage: "square.and.arrow.down.on.square")
                    }
                    .buttonStyle(.glass)
                    .accessibilityIdentifier("testSaveSnapshot")
                }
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
                if rows.isEmpty {
                    if let root, let scalar = ScalarNode.iconAndText(root) {
                        HStack(alignment: .center, spacing: 8) {
                            Image(systemName: scalar.icon)
                                .font(.system(size: 10))
                                .foregroundStyle(.secondary)
                                .frame(width: 16, height: 16)
                                .padding(.leading, 36)
                                .frame(width: 52, alignment: .leading)
                                .help(ScalarNode.iconHelp(scalar.icon))
                            if scalar.icon == "checkmark.seal" {
                                Toggle("", isOn: Binding(
                                    get: { scalar.text == "true" },
                                    set: { _ in commitRootScalar(text: scalar.text == "true" ? "false" : "true") }
                                ))
                                .labelsHidden()
                                .toggleStyle(.switch)
                                .controlSize(.small)
                                .tint(.accentColor)
                            } else {
                                TextField("", text: Binding(
                                    get: { scalar.text },
                                    set: { newValue in
                                        if scalar.icon == "number" || scalar.icon == "number.circle",
                                           !ScalarNode.isValidNumericDraft(newValue, isFloating: scalar.icon == "number.circle") { return }
                                        commitRootScalar(text: newValue)
                                    }
                                ))
                                .font(editorFont)
                                .textFieldStyle(.plain)
                            }
                            Spacer(minLength: 0)
                            Button(role: .destructive) {
                                clearRoot()
                            } label: {
                                Image(systemName: "minus")
                                    .frame(width: 12, height: 12)
                            }
                            .buttonStyle(.glass)
                            .controlSize(.small)
                            .help("Clear root")
                        }
                        .padding(.leading, 12)
                        .padding(.trailing, 12)
                        .padding(.vertical, 8)
                    } else if isEmptyObjectRoot {
                        HStack(alignment: .center, spacing: 8) {
                            Image(systemName: "chevron.down.circle")
                                .font(.system(size: 14))
                                .foregroundStyle(.secondary)
                                .frame(width: 25, alignment: .leading)
                            Text("{}")
                                .font(editorFont)
                                .foregroundStyle(.secondary)
                                .accessibilityIdentifier("newDocument.rootObject")
                            Spacer(minLength: 0)
                            ObjectAddButton(row: DictRow(id: [], label: "root", helpLabel: "root", indent: 0, buttonIsSquare: false, node: .object(object), valueIcon: nil, valueText: nil, isExpanded: true), aiHelpMode: aiHelpMode, layout: layout) { type in
                                addMemberToRoot(type: type)
                            }
                            Button(role: .destructive) {
                                clearRoot()
                            } label: {
                                Image(systemName: "minus")
                                    .frame(width: 12, height: 12)
                            }
                            .buttonStyle(.glass)
                            .controlSize(.small)
                            .help("Clear root")
                        }
                        .padding(.leading, 12)
                        .padding(.trailing, 12)
                        .padding(.vertical, 8)
                    } else if isEmptyVectorRoot {
                        HStack(alignment: .center, spacing: 8) {
                            Image(systemName: "chevron.down.square")
                                .font(.system(size: 14))
                                .foregroundStyle(.secondary)
                                .frame(width: 25, alignment: .leading)
                            Text("[]")
                                .font(editorFont)
                                .foregroundStyle(.secondary)
                                .accessibilityIdentifier("newDocument.rootVector")
                            Spacer(minLength: 0)
                            VectorAddButton(row: DictRow(id: [], label: "root", helpLabel: "root", indent: 0, buttonIsSquare: true, node: rootNode, valueIcon: nil, valueText: nil, isExpanded: true), aiHelpMode: aiHelpMode, layout: layout) { type in
                                addElementToRoot(type: type)
                            }
                            Button(role: .destructive) {
                                clearRoot()
                            } label: {
                                Image(systemName: "minus")
                                    .frame(width: 12, height: 12)
                            }
                            .buttonStyle(.glass)
                            .controlSize(.small)
                            .help("Clear root")
                        }
                        .padding(.leading, 12)
                        .padding(.trailing, 12)
                        .padding(.vertical, 8)
                    } else {
                        HStack(spacing: 8) {
                            Menu {
                                Button("object") { setRootContainer(type: "object") }
                                Button("vector") { setRootContainer(type: "vector") }
                            } label: {
                                Image(systemName: "plus")
                                    .frame(width: 12, height: 12)
                            }
                            .buttonStyle(.glass)
                            .controlSize(.small)
                            .help("Choose root type")
                            .accessibilityLabel("Choose root type")
                            .accessibilityIdentifier("newDocument.chooseRootType")
                            Text("Empty root item")
                                .font(editorFont)
                                .foregroundStyle(.secondary)
                                .accessibilityIdentifier("newDocument.emptyRootItem")
                            Spacer(minLength: 0)
                        }
                        .padding(.leading, 12)
                        .padding(.trailing, 12)
                        .padding(.vertical, 8)
                    }
                }
                ForEach(rows) { row in
                    HStack(alignment: .center, spacing: 8) {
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
                            .frame(width: 25, alignment: .leading)

                            if !row.label.isEmpty {
                                aiDraggable(row, "key") {
                                    TextField("", text: keyBinding(for: row), onCommit: {
                                        commitKey(for: row, text: keyDrafts[NodePaths.draftID(row.id)] ?? row.label)
                                    })
                                    .font(editorFont)
                                    .textFieldStyle(.plain)
                                    .foregroundStyle(.blue)
                                    .fixedSize()
                                }
                                .padding(.leading, CGFloat(row.indent) * 20)
                            } else if row.label.isEmpty {
                                Text(row.helpLabel)
                                    .font(editorFont)
                                    .foregroundStyle(.secondary)
                                    .padding(.leading, CGFloat(row.indent) * 20)
                            }
                        } else {
                            if let valueIcon = row.valueIcon {
                                aiDraggable(row, "valueIcon") {
                                    Image(systemName: valueIcon)
                                        .font(.system(size: 10))
                                        .foregroundStyle(.secondary)
                                        .frame(width: 16, height: 16)
                                        .padding(.leading, 36)
                                        .frame(width: 52, alignment: .leading)
                                        .help(ScalarNode.iconHelp(valueIcon))
                                }
                            } else {
                                Color.clear.frame(width: 25, height: 1)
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
                                    .padding(.leading, row.valueIcon == nil ? 15 : 0)
                                }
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

                        if case .vector = row.node {
                            VectorAddButton(row: row, aiHelpMode: aiHelpMode, layout: layout) { addElement(to: row, type: $0) }
                        } else if isObjectRow(row) {
                            ObjectAddButton(row: row, aiHelpMode: aiHelpMode, layout: layout) { addMember(to: row, type: $0) }
                        }

                        aiDraggable(row, "deleteButton") {
                            Button(role: .destructive) {
                                requestDelete(row)
                            } label: {
                                Image(systemName: "minus")
                                    .frame(width: 12, height: 12)
                            }
                            .buttonStyle(.glass)
                            .controlSize(.small)
                            .help("Delete \(row.helpLabel)")
                        }
                    }
                    .padding(.leading, row.node == nil ? row.leadingPadding - 37 : 0)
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
