import SwiftUI

final class VectorNode {
    static func addElement(root: rfl.Generic, row: DictRow, type: String) -> rfl.Generic? {
        guard case .vector = row.node, let element = NodeFactory.makeElement(type: type) else { return nil }
        guard let existing = NodePaths.parent(in: root, for: row.id),
              let vector = vops.Dict.getVector(existing).value else { return nil }
        let updated = dictAppend(vector, element)
        if row.id.isEmpty { return updated }
        return vops.Dict.set_at_pointer(root, std.string(NodePaths.pointer(for: row.id)), updated).value
    }

    static func removeElement(root: rfl.Generic, parentPath: [String], index: Int) -> rfl.Generic? {
        guard let parent = NodePaths.parent(in: root, for: parentPath),
              let vector = vops.Dict.getVector(parent).value else { return nil }
        let removed = dictRemoveElement(vector, index)
        return parentPath.isEmpty
            ? dictVector(removed)
            : vops.Dict.set_at_pointer(root, std.string(NodePaths.pointer(for: parentPath)), dictVector(removed)).value
    }
}
