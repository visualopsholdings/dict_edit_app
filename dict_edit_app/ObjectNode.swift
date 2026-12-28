import SwiftUI

final class ObjectNode {
    static func uniqueKey(in object: vops.DictO, base: String = "name") -> String {
        let existing = Set(object.map { String($0.first) })
        var key = base
        var suffix = 1
        while existing.contains(key) {
            key = "\(base)\(suffix)"
            suffix += 1
        }
        return key
    }

    static func addMember(root: rfl.Generic, path: [String], type: String) -> rfl.Generic? {
        guard let element = NodeFactory.makeElement(type: type) else { return nil }
        guard let existing = NodePaths.parent(in: root, for: path),
              let object = vops.Dict.getObject(existing).value else { return nil }
        let key = uniqueKey(in: object)
        let member = dictInsertMember(object, std.string(key), element)
        return replaceObject(root: root, path: path, object: member)
    }

    static func removeKey(root: rfl.Generic, parentPath: [String], key: String) -> rfl.Generic? {
        guard let parent = NodePaths.parent(in: root, for: parentPath),
              let object = vops.Dict.getObject(parent).value else { return nil }
        let removed = dictRemoveKey(object, std.string(key))
        return replaceObject(root: root, path: parentPath, object: removed)
    }

    static func renameKey(root: rfl.Generic, parentPath: [String], oldKey: String, newKey: String) -> rfl.Generic? {
        guard let parent = NodePaths.parent(in: root, for: parentPath),
              let object = vops.Dict.getObject(parent).value else { return nil }
        let renamed = dictRenameKey(object, std.string(oldKey), std.string(newKey))
        return replaceObject(root: root, path: parentPath, object: renamed)
    }

    private static func replaceObject(root: rfl.Generic, path: [String], object: vops.DictO) -> rfl.Generic? {
        if path.isEmpty {
            return dictObject(object)
        }
        return vops.Dict.set_at_pointer(root, std.string(NodePaths.pointer(for: path)), dictObject(object)).value
    }
}
