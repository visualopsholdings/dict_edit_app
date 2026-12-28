import SwiftUI
import UniformTypeIdentifiers
#if canImport(AppKit)
import AppKit
#endif

struct TextFile: FileDocument {
    static var readableContentTypes: [UTType] { [.plainText, .utf8PlainText, .json, .yaml] }

    init() {}

    init(configuration: ReadConfiguration) throws {}

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        Data("{}".utf8).fileWrapper()
    }
}

extension Data {
    func fileWrapper() -> FileWrapper {
        FileWrapper(regularFileWithContents: self)
    }
}

@MainActor
final class OpenDocumentsStore {
    static let shared = OpenDocumentsStore()

    private let storageKey = "openedDocumentBookmarks"
    private var bookmarks: [String: Data]
    private var activeScopes: [String: URL] = [:]
    private var hasRestored = false
    private var isTerminating = false

    init() {
        bookmarks = UserDefaults.standard.dictionary(forKey: storageKey) as? [String: Data] ?? [:]
    }

    func register(_ url: URL) {
        guard url.isFileURL else { return }
        let key = key(for: url)
        let didStartAccessing = url.startAccessingSecurityScopedResource()
        defer {
            if didStartAccessing {
                url.stopAccessingSecurityScopedResource()
            }
        }
        guard let data = try? url.bookmarkData(
            options: [],
            includingResourceValuesForKeys: nil,
            relativeTo: nil
        ) else { return }
        bookmarks[key] = data
        save()
    }

    func unregister(_ url: URL) {
        guard url.isFileURL, !isTerminating else { return }
        let key = key(for: url)
        if let scopedURL = activeScopes.removeValue(forKey: key) {
            scopedURL.stopAccessingSecurityScopedResource()
        }
        guard bookmarks.removeValue(forKey: key) != nil else { return }
        save()
    }

    func prepareForTermination() {
        isTerminating = true
        save()
    }

    func commit() {
        save()
    }

    @discardableResult
    func restoreIfNeeded(openDocument: OpenDocumentAction) async -> Bool {
        guard !hasRestored else { return false }
        hasRestored = true

        var restoredCount = 0
        for (key, url, didStartAccessing) in resolvedBookmarks() {
            do {
                try await openDocument(at: url)
                restoredCount += 1
                if didStartAccessing {
                    activeScopes[key] = url
                }
            } catch {
                if didStartAccessing {
                    url.stopAccessingSecurityScopedResource()
                }
                bookmarks.removeValue(forKey: key)
            }
        }
        save()
        return restoredCount > 0
    }

    #if canImport(AppKit)
    func restoreWithDocumentController() {
        guard !hasRestored else { return }
        hasRestored = true
        Task { @MainActor in
            for (key, url, didStartAccessing) in self.resolvedBookmarks() {
                await withCheckedContinuation { continuation in
                    NSDocumentController.shared.openDocument(
                        withContentsOf: url,
                        display: true
                    ) { _, _, error in
                        if error != nil {
                            Task { @MainActor in
                                self.bookmarks.removeValue(forKey: key)
                                self.save()
                            }
                        }
                        continuation.resume()
                    }
                }
                if didStartAccessing {
                    self.activeScopes[key] = url
                }
            }
            self.save()
        }
    }
    #endif

    private func resolvedBookmarks() -> [(key: String, url: URL, didStartAccessing: Bool)] {
        var result: [(key: String, url: URL, didStartAccessing: Bool)] = []
        for (storedKey, data) in bookmarks {
            var stale = false
            guard let url = try? URL(
                resolvingBookmarkData: data,
                options: [],
                relativeTo: nil,
                bookmarkDataIsStale: &stale
            ) else {
                bookmarks.removeValue(forKey: storedKey)
                continue
            }
            let key = key(for: url)
            if key != storedKey {
                bookmarks.removeValue(forKey: storedKey)
            }
            let didStartAccessing = url.startAccessingSecurityScopedResource()
            guard FileManager.default.fileExists(atPath: url.path) else {
                if didStartAccessing {
                    url.stopAccessingSecurityScopedResource()
                }
                bookmarks.removeValue(forKey: key)
                continue
            }
            if stale, let refreshed = try? url.bookmarkData(
                options: [],
                includingResourceValuesForKeys: nil,
                relativeTo: nil
            ) {
                bookmarks[key] = refreshed
            }
            result.append((key, url, didStartAccessing))
        }
        return result
    }

    private func key(for url: URL) -> String {
        url.standardizedFileURL.path
    }

    private func save() {
        UserDefaults.standard.set(bookmarks, forKey: storageKey)
    }
}

#if canImport(AppKit)
final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool {
        true
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        OpenDocumentsStore.shared.restoreWithDocumentController()
    }

    func applicationWillTerminate(_ notification: Notification) {
        OpenDocumentsStore.shared.prepareForTermination()
    }
}
#endif

@main
struct DictEditApp: App {
    #if canImport(AppKit)
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    #endif

    var body: some Scene {
        DocumentGroup(newDocument: TextFile()) { configuration in
            ContentView(fileURL: configuration.fileURL)
        }
    }
}
