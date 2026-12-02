import AppKit
import SwiftUI

/// FuFF Convert als Werkzeug der FuFF Suite.
@MainActor
public final class ConvertModule: ObservableObject {
    let model = QueueModel()

    public init() {}

    public var view: some View {
        ContentView()
            .environmentObject(model)
    }

    /// Einträge für das Ablage-Menü
    public var fileCommands: some View {
        Button("Dateien hinzufügen …") { ContentView.openFiles(model: self.model) }
            .keyboardShortcut("o")
    }
}
