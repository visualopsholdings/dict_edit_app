import SwiftUI
import Combine

final class LayoutHintStore: ObservableObject {
    @Published var offsets: [String: CGSize] = [:]
    private var dragStartOffsets: [String: CGFloat] = [:]

    private let hintsURL = URL(fileURLWithPath: "/Users/paul/Dev/dict_edit_app/AI_LAYOUT_HINTS.json")
    private let logURL = URL(fileURLWithPath: "/Users/paul/Dev/dict_edit_app/AI_LAYOUT_HINTS_LOG.jsonl")

    init() {
        load()
    }

    func load() {
        guard let data = try? Data(contentsOf: hintsURL),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: [String: Double]] else { return }
        var loaded: [String: CGSize] = [:]
        for (key, value) in object {
            loaded[key] = CGSize(width: value["x"] ?? 0, height: value["y"] ?? 0)
        }
        offsets = loaded
    }

    func save() {
        let object = offsets.mapValues { ["x": Double($0.width), "y": Double($0.height)] }
        guard let data = try? JSONSerialization.data(withJSONObject: object, options: [.prettyPrinted, .sortedKeys]) else { return }
        try? data.write(to: hintsURL, options: .atomic)
    }

    func key(for row: DictRow, _ kind: String) -> String {
        "\(NodePaths.draftID(row.id))::\(kind)"
    }

    func dragChanged(key: String, translation: CGFloat) {
        let start = dragStartOffsets[key] ?? (offsets[key]?.width ?? 0)
        dragStartOffsets[key] = start
        offsets[key] = CGSize(width: start + translation, height: 0)
    }

    func dragEnded(row: DictRow, kind: String, translation: CGFloat) {
        let key = key(for: row, kind)
        let start = dragStartOffsets.removeValue(forKey: key) ?? 0
        let offset = CGSize(width: start + translation, height: 0)
        record(row: row, kind: kind, offset: offset)
    }

    func record(row: DictRow, kind: String, offset: CGSize) {
        offsets[key(for: row, kind)] = offset
        let entry: [String: Any] = [
            "rowID": row.id,
            "rowLabel": row.label,
            "rowHelpLabel": row.helpLabel,
            "kind": kind,
            "x": Double(offset.width),
            "y": Double(offset.height),
            "timestamp": ISO8601DateFormatter().string(from: Date())
        ]
        if let data = try? JSONSerialization.data(withJSONObject: entry),
           let line = String(data: data, encoding: .utf8) {
            if let handle = try? FileHandle(forWritingTo: logURL) {
                try? handle.seekToEnd()
                try? handle.write(contentsOf: Data((line + "\n").utf8))
                try? handle.close()
            } else {
                try? Data((line + "\n").utf8).write(to: logURL, options: .atomic)
            }
        }
        save()
    }
}

struct AIDragModifier: ViewModifier {
    @ObservedObject var store: LayoutHintStore
    let row: DictRow
    let kind: String
    let enabled: Bool

    func body(content: Content) -> some View {
        if enabled {
            let key = store.key(for: row, kind)
            content
                .offset(x: store.offsets[key]?.width ?? 0)
                .simultaneousGesture(
                    DragGesture(minimumDistance: 2)
                        .onChanged { value in
                            store.dragChanged(key: key, translation: value.translation.width)
                        }
                        .onEnded { value in
                            store.dragEnded(row: row, kind: kind, translation: value.translation.width)
                        }
                )
        } else {
            content
        }
    }
}

extension View {
    func aiDraggable(_ row: DictRow, _ kind: String, layout: LayoutHintStore, enabled: Bool) -> some View {
        modifier(AIDragModifier(store: layout, row: row, kind: kind, enabled: enabled))
    }
}
