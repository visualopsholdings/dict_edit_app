# Dict Editor

Small macOS SwiftUI app for viewing and editing JSON/YAML-backed dictionary data as a tree.

The app uses Swift/C++ interop to call the `vops::Dict` API from the sibling [`dict`](https://github.com/visualopsholdings/dict) project directly (no separate bridge layer).

## Requirements

- macOS with Xcode installed (project currently uses the local Xcode 26.x/Swift 6 toolchain).
- A local build of `dict` at `$HOME/Dev/dict` (or update the project header/library paths).
- `dict` dependencies available as configured by this project (ReflectCpp, Boost, BSON, Dates; YAML runtime support depends on the `dict` build).

## Build

1. Build `dict` in `$HOME/Dev/dict` (Debug build expected by default paths).
2. Open `dict_edit_app.xcodeproj` in Xcode.
3. Build and run the `dict_edit_app` scheme.

The Xcode project is configured with:
- Swift/C++ interop (`objcxx`)
- bridging header: `dict_edit_app/DictBridge.h`
- include/library paths pointing at `$HOME/Dev/dict` build outputs and `/usr/local`

## Features

- Open JSON documents (`.json`) in a document-based SwiftUI app.
- Tree view for objects, vectors, and scalar values.
- Inline editing for keys and scalar values (string/number/bool/double).
- Add/delete object members and vector elements.
- Undo/redo for edits.
- In-memory edits with Save / close-save prompt.
- Reopens previously opened documents on launch.

## Project Layout

- `dict_edit_app/MyApp.swift` - app entry, document model, open-document restore, app lifecycle.
- `dict_edit_app/ContentView.swift` - main editor view and document/edit orchestration.
- `dict_edit_app/NodeModel.swift` - row/tree model and row collection.
- `dict_edit_app/ObjectNode.swift` / `ObjectView.swift` - object operations/UI.
- `dict_edit_app/VectorNode.swift` / `VectorView.swift` - vector operations/UI.
- `dict_edit_app/ScalarNode.swift` / `ScalarView.swift` - scalar operations/UI.
- `dict_edit_app/UndoModel.swift` - undo/redo snapshot support.
- `dict_edit_app/SettingsView.swift` - app settings.
- `dict_edit_app/DictBridge.h` - C++ includes/type aliases/helpers for Swift interop.
