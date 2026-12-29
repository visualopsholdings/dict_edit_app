import Foundation

final class UndoModel: NSObject {
    struct Snapshot {
        let root: rfl.Generic?
        let expandedPaths: Set<[String]>
        let keyDrafts: [String: String]
        let valueDrafts: [String: String]
        let keyOrders: [String: [String]]
        let isDirty: Bool
    }

    var undoManager: UndoManager?
    var onRestore: ((Snapshot) -> Void)?

    func registerUndo(before: Snapshot, after: Snapshot, name: String) {
        guard let undoManager else { return }
        undoManager.registerUndo(withTarget: self) { target in
            target.registerUndo(before: after, after: before, name: name)
            target.onRestore?(before)
        }
        if !undoManager.isUndoing {
            undoManager.setActionName(name)
        } else {
            undoManager.setActionName(name)
        }
    }
}
