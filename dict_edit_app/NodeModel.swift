import SwiftUI

enum DictNode {
    case object(DictObjectOptional)
    case vector(DictVectorOptional)

    var isVector: Bool {
        if case .vector = self { return true }
        return false
    }

    var hasSubItems: Bool {
        switch self {
        case .object(let object): return object.value?.isEmpty == false
        case .vector(let vector): return vector.value?.isEmpty == false
        }
    }
}

struct DictRow: Identifiable {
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
        12 + CGFloat(indent) * 20 - (leadingIconIsSquare == nil ? 0 : 18)
    }
}

enum NodePaths {
    static func draftID(_ path: [String]) -> String {
        path.joined(separator: "\u{1}")
    }

    static func pointer(for path: [String]) -> String {
        path.map { component in
            let raw = component.hasPrefix("[") && component.hasSuffix("]")
                ? String(component.dropFirst().dropLast())
                : component
            let escaped = raw.replacingOccurrences(of: "~", with: "~0").replacingOccurrences(of: "/", with: "~1")
            return "/" + escaped
        }.joined()
    }

    static func parent(in root: rfl.Generic, for path: [String]) -> rfl.Generic? {
        path.isEmpty ? root : vops.Dict.find_pointer(root, std.string(pointer(for: path))).value
    }
}

enum NodeFactory {
    static func makeElement(type: String) -> rfl.Generic? {
        switch type {
        case "object": return dictEmptyObject()
        case "vector": return dictEmptyVector()
        default: return ScalarNode.makeElement(type: type)
        }
    }
}

struct NodeAddMenu: View {
    let help: String
    let onSelect: (String) -> Void

    var body: some View {
        Menu {
            Button("object") { onSelect("object") }
            Button("vector") { onSelect("vector") }
            Button("string") { onSelect("string") }
            Button("bool") { onSelect("bool") }
            Button("number") { onSelect("number") }
            Button("double") { onSelect("double") }
        } label: {
            Image(systemName: "plus")
        }
        .menuStyle(.borderedButton)
        .buttonStyle(.glass)
        .controlSize(.small)
        .help(help)
    }
}

func collectRows(
    node: DictNode?,
    path: [String],
    indent: Int,
    expandedPaths: Set<[String]>,
    into result: inout [DictRow],
    leading: (isSquare: Bool, collapsePath: [String])? = nil
) {
    guard let node else { return }
    var nextLeading = leading
    switch node {
    case .object(let object):
        guard let value = object.value else { return }
        for entry in value {
            let key = String(entry.first)
            let childPath = path + [key]
            let (childNode, scalar, isEmptyObject) = NodeClassifier.classifyObjectMember(object, key: key)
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
                collectRows(node: childNode, path: childPath, indent: indent + 1, expandedPaths: expandedPaths, into: &result)
            }
        }
    case .vector(let vector):
        guard let elements = vector.value else { return }
        for (index, element) in elements.enumerated() {
            let part = "[\(index)]"
            let childPath = path + [part]
            let childNode = NodeClassifier.classifyVectorElement(element)
            let expanded = childNode != nil && expandedPaths.contains(childPath)
            if expanded, let childNode {
                nextLeading = nil
                collectRows(
                    node: childNode,
                    path: childPath,
                    indent: indent + 1,
                    expandedPaths: expandedPaths,
                    into: &result,
                    leading: (isSquare: childNode.isVector, collapsePath: childPath)
                )
                continue
            }
            let scalar = childNode == nil ? ScalarNode.iconAndText(element) : nil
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

enum NodeClassifier {
    static func classifyObjectMember(_ object: DictObjectOptional, key: String) -> (node: DictNode?, scalar: (icon: String, text: String)?, isEmptyObject: Bool) {
        let subObject = vops.Dict.getObject(object, std.string(key))
        let subVector = subObject.value == nil ? vops.Dict.getVector(object, std.string(key)) : DictVectorOptional()
        let isEmptyObject = subObject.value?.isEmpty == true
        let node: DictNode? = isEmptyObject
            ? nil
            : (subObject.value != nil
                ? .object(subObject)
                : (subVector.value != nil ? .vector(subVector) : nil))
        let scalar = node == nil
            ? vops.Dict.getGeneric(object, std.string(key)).value.flatMap { ScalarNode.iconAndText($0) }
            : nil
        return (node, scalar, isEmptyObject)
    }

    static func classifyVectorElement(_ element: rfl.Generic) -> DictNode? {
        let subObject = vops.Dict.getObject(element)
        let subVector = subObject.value == nil ? vops.Dict.getVector(element) : DictVectorOptional()
        return subObject.value != nil
            ? .object(subObject)
            : (subVector.value != nil ? .vector(subVector) : nil)
    }

    static func allExpandablePaths(node: DictNode?, path: [String], into paths: inout Set<[String]>) {
        guard let node else { return }
        switch node {
        case .object(let object):
            guard let value = object.value else { return }
            for entry in value {
                let key = String(entry.first)
                let childPath = path + [key]
                let (childNode, _, _) = classifyObjectMember(object, key: key)
                if childNode != nil {
                    paths.insert(childPath)
                    allExpandablePaths(node: childNode, path: childPath, into: &paths)
                }
            }
        case .vector(let vector):
            guard let elements = vector.value else { return }
            for (index, element) in elements.enumerated() {
                let childPath = path + ["[\(index)]"]
                if let childNode = classifyVectorElement(element) {
                    paths.insert(childPath)
                    allExpandablePaths(node: childNode, path: childPath, into: &paths)
                }
            }
        }
    }
}
