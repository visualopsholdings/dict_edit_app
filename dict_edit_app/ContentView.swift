import SwiftUI

struct ContentView: View {
    @Binding var document: TextFile
    @State private var isMonospaced = false
    @State private var fontSize: CGFloat = 16
    @AppStorage("editorFontSize") private var storedFontSize: Double = 16

    private var wordCount: Int {
        let words = document.text.split { $0.isWhitespace || $0.isNewline }
        return words.count
    }

    private var characterCount: Int {
        document.text.count
    }

    private var lineCount: Int {
        if document.text.isEmpty { return 0 }
        return document.text.split(separator: "\n", omittingEmptySubsequences: false).count
    }

    var body: some View {
        VStack(spacing: 0) {
            editor
            Divider()
            statusBar
        }
        .onAppear {
            fontSize = CGFloat(storedFontSize)
        }
        .onChange(of: fontSize) { _, newValue in
            storedFontSize = Double(newValue)
        }
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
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
        TextEditor(text: $document.text)
            .font(isMonospaced ? .system(size: fontSize, design: .monospaced) : .system(size: fontSize))
            .scrollContentBackground(.hidden)
            .padding(12)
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
            Text("\(wordCount) words")
            Text("\(characterCount) characters")
            Text("\(lineCount) lines")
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

#Preview {
    ContentView(document: .constant(TextFile(text: "Hello, world")))
}
