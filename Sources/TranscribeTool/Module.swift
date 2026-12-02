import AppKit
import SwiftUI

/// FuFF Transcribe als Werkzeug der FuFF Suite.
@MainActor
public final class TranscribeModule: ObservableObject {
    let store = Store()

    public init() {}

    public var view: some View {
        ContentView()
            .environmentObject(store)
    }

    /// Einträge für das Ablage-Menü
    public var fileCommands: some View {
        Button("Dateien öffnen …") { openFiles(store: self.store) }
            .keyboardShortcut("o")
    }
}

@MainActor
func openFiles(store: Store) {
    let panel = NSOpenPanel()
    panel.allowsMultipleSelection = true
    panel.canChooseDirectories = true
    panel.canChooseFiles = true
    panel.prompt = "Laden"
    if panel.runModal() == .OK { store.add(urls: panel.urls) }
}
