import AppKit
import SwiftUI

/// Was die Suite der Transkription vom geöffneten Projekt mitgibt.
public struct TranskriptProjekt {
    /// Projektordner – erkennt, welche Transkripte zu diesem Projekt gehören
    public var pfad: String
    public var titel: String
    /// Im Projekt verknüpfter Film (nil = noch keiner)
    public var film: URL?
    /// Namen aus der Personenliste – zur Auswahl für die Sprecher
    public var personen: [String]
    /// Schreibt das Transkript (CSV aus FuFF Transcribe) mit diesem Dateinamen ins Projekt
    public var uebernehmen: @MainActor (Data, String) -> Void

    public init(pfad: String, titel: String, film: URL?, personen: [String],
                uebernehmen: @escaping @MainActor (Data, String) -> Void) {
        self.pfad = pfad
        self.titel = titel
        self.film = film
        self.personen = personen
        self.uebernehmen = uebernehmen
    }
}

/// FuFF Transcribe als Werkzeug der FuFF Tools.
@MainActor
public final class TranscribeModule: ObservableObject {
    let store = Store()

    public init() {}

    public var view: some View {
        ContentView()
            .environmentObject(store)
    }

    /// Das geöffnete Projekt (nil = kein Projekt)
    public func verbinde(_ projekt: TranskriptProjekt?) {
        store.projekt = projekt
    }

    /// Sprecher, die seit dem letzten Aufruf einen anderen Namen bekommen haben (alt → neu, nur der Name ohne Funktion)
    public func namensAenderungen() -> [(alt: String, neu: String)] { store.namensAenderungen() }

    /// Personen wurden umbenannt (im Projekt oder in einem anderen Werkzeug): Sprechernamen anpassen
    public func umbenennen(_ liste: [(alt: String, neu: String)]) { store.umbenennen(liste) }

    /// Einträge für das Ablage-Menü
    public var fileCommands: some View {
        Group {
            Button("Dateien hinzufügen …") { openFiles(store: self.store) }
                .keyboardShortcut("i")
            Button("Teile einer Aufnahme als ein Transkript …") { openParts(store: self.store) }
                .keyboardShortcut("o", modifiers: [.command, .option])
        }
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

/// Mehrere Dateien, die zusammen eine Aufnahme sind (z. B. die 512-MB-Teile eines Rekorders)
@MainActor
func openParts(store: Store) {
    let panel = NSOpenPanel()
    panel.title = "Teile einer Aufnahme"
    panel.message = "Alle Teile einer Aufnahme wählen. Sie werden nach Dateinamen geordnet und als ein Transkript behandelt."
    panel.allowsMultipleSelection = true
    panel.canChooseDirectories = false
    panel.canChooseFiles = true
    panel.prompt = "Als ein Transkript laden"
    if panel.runModal() == .OK { store.addAlsEinTranskript(urls: panel.urls) }
}
