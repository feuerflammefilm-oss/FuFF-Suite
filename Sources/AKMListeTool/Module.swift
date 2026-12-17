import FuFFCore
import AppKit
import SwiftUI

/// FuFF AKM-Liste als Werkzeug der FuFF Suite.
@MainActor
public final class AKMListeModule: ObservableObject {
    let model = AppModel()

    public init() {}

    public var view: some View {
        ContentView()
            .environmentObject(model)
    }

    /// Das geöffnete Projekt der Suite: EDL, Musikspuren und Kopfdaten kommen von dort
    public func verbinde(_ daten: ProjektDaten?) { model.verbinde(daten) }
    public func sichern() { model.sichernImProjekt() }

    public var newItemCommands: some View { NewItemCommands(model: model) }
    public var saveItemCommands: some View { SaveItemCommands(model: model) }

    /// Kommandozeile (Selbsttest beim Bauen): `FuFF-Suite akm --cli …` bzw. `akm --suche …`
    nonisolated public static func runCLI(_ arguments: [String]) -> Bool {
        CLI.runIfRequested(arguments)
    }
}

private struct NewItemCommands: View {
    @ObservedObject var model: AppModel

    var body: some View {
        Button("Neu") { ContentView.newList(model) }
            .keyboardShortcut("n", modifiers: .command)
        Button("Öffnen …") { ContentView.openPanel(model) }
            .keyboardShortcut("o", modifiers: .command)
    }
}

private struct SaveItemCommands: View {
    @ObservedObject var model: AppModel

    var body: some View {
        Button("Liste schließen") {
            guard !model.edls.isEmpty, ContentView.confirmDiscard(model) else { return }
            model.closeAll()
        }
        .keyboardShortcut("w", modifiers: .command)
        .disabled(model.edls.isEmpty)
        Button("Sichern") { ContentView.save(model, asNew: false) }
            .keyboardShortcut("s", modifiers: .command)
            .disabled(model.edls.isEmpty)
        Button("Sichern unter …") { ContentView.save(model, asNew: true) }
            .keyboardShortcut("s", modifiers: [.command, .shift])
            .disabled(model.edls.isEmpty)
    }
}
