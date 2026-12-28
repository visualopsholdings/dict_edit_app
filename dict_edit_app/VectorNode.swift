import SwiftUI

final class VectorNode {
    static func addElement(root: rfl.Generic, row: DictRow, type: String) -> rfl.Generic? {
        guard case .vector = row.node, let element = NodeFactory.makeElement(type: type) else { return nil }
        let path = NodePaths.pointer(for: row.id)
        guard let existing = vops.Dict.find_pointer(root, std.string(path)).value,
              let vector = vops.Dict.getVector(existing).value else { return nil }
        return vops.Dict.set_at_pointer(root, std.string(path), dictAppend(vector, element)).value
    }

    static func removeElement(root: rfl.Generic, parentPath: [String], index: Int) -> rfl.Generic? {
        guard let parent = NodePaths.parent(in: root, for: parentPath),
              let vector = vops.Dict.getVector(parent).value else { return nil }
        let removed = dictRemoveElement(vector, index)
        let pointer = NodePaths.pointer(for: parentPath)
        return parentPath.isEmpty
            ? dictVector(removed)
            : vops.Dict.set_at_pointer(root, std.string(pointer), dictVector(removed)).value
    }
}
