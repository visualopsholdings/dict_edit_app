import SwiftUI

final class AppSettings {
    static let shared = AppSettings()

    var confirmDeleteGroupItems: Bool {
        get { UserDefaults.standard.object(forKey: "confirmDeleteGroupItems") as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: "confirmDeleteGroupItems") }
    }

    var editorFontSize: Double {
        get { UserDefaults.standard.object(forKey: "editorFontSize") as? Double ?? 16 }
        set { UserDefaults.standard.set(newValue, forKey: "editorFontSize") }
    }
}

struct SettingsView: View {
    @AppStorage("confirmDeleteGroupItems") private var confirmDeleteGroupItems = true

    var body: some View {
        Form {
            Toggle("Confirm before deleting objects and vectors with sub-items", isOn: $confirmDeleteGroupItems)
        }
        .padding(20)
        .frame(width: 420)
    }
}
