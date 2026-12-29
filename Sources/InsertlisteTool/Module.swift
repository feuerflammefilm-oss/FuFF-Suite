import FuFFCore
import AppKit
import SwiftUI

/// FuFF Insertliste als Werkzeug der FuFF Tools.
@MainActor
public final class InsertlisteModule: ObservableObject {
    let model = AppModel()

    public init() {}

    /// Nur wenn die Insertliste vorne ist, gehören ihr Pfeiltasten, J K L und Leertaste.
    public var isActive: Bool {
        get { model.isActive }
        set { model.isActive = newValue }
    }

    public var view: some View {
        ContentView()
            .environmentObject(model)
    }

    /// Das geöffnete Projekt der Suite: Film, EDL, Transkript, Kopfdaten und Personen kommen von dort
    public func verbinde(_ daten: ProjektDaten?) { model.verbinde(daten) }
    public func sichern() { model.sichernImProjekt() }
    /// In der Insertliste angelegte Personen, die im Projekt noch fehlen – die Suite übernimmt sie als Protagonist/innen
    public func namensAenderungen() -> [Umbenennung] { model.namensAenderungen() }
    public func neuePersonen() -> [(name: String, funktion: String)] { model.neuePersonen() }

    public var newItemCommands: some View { NewItemCommands(model: model) }
    public var saveItemCommands: some View { SaveItemCommands(model: model) }
    public var insertMenu: some View { InsertMenu(model: model) }
    public var filmMenu: some View { FilmMenu(model: model) }

    /// Kommandozeile (Selbsttest beim Bauen): `FuFF-Suite insertliste --cli …`
    nonisolated public static func runCLI(_ arguments: [String]) -> Bool {
        CLI.runIfRequested(arguments)
    }
}

private struct NewItemCommands: View {
    @ObservedObject var model: AppModel

    var body: some View {
        Button("Liste leeren und neu beginnen") { ContentView.newList(model) }
                    Button("Andere Liste öffnen …") { ContentView.openPanel(model) }
                }
}

private struct SaveItemCommands: View {
    @ObservedObject var model: AppModel

    var body: some View {
        Button("Liste schließen") {
            if model.dirty, !model.projekt.inserts.isEmpty {
                guard ContentView.confirmDiscard(model) else { return }
            }
            model.closeAll()
        }
        .keyboardShortcut("w", modifiers: .command)
        Button("Sichern") { ContentView.save(model, asNew: false) }
            .keyboardShortcut("s", modifiers: .command)
        Button("Sichern unter …") { ContentView.save(model, asNew: true) }
            .keyboardShortcut("s", modifiers: [.command, .shift])
        Divider()
        Button("Als Word exportieren …") { ContentView.exportPanel(model) }
            .keyboardShortcut("e", modifiers: .command)
            .disabled(model.projekt.inserts.isEmpty)
    }
}

private struct InsertMenu: View {
    @ObservedObject var model: AppModel

    var body: some View {
        Button("Neue Person beginnen") { model.neu(.person) }
            .keyboardShortcut("1", modifiers: .command)
        Button("Neuer Titel beginnen") { model.neu(.titel) }
            .keyboardShortcut("2", modifiers: .command)
        Button("Neuer Ort beginnen") { model.neu(.ort) }
            .keyboardShortcut("3", modifiers: .command)
        Button("Neuer Credit beginnen") { model.neu(.credit) }
            .keyboardShortcut("4", modifiers: .command)
        Divider()
        Button("Timecode der markierten Zeile auf Filmstelle setzen") { model.tcUebernehmen() }
            .keyboardShortcut("t", modifiers: .command)
            .disabled(model.selection.isEmpty || !model.hasFilm)
        Button("Timecodes verschieben …") { model.verschiebenFragen() }
            .keyboardShortcut("t", modifiers: [.command, .option])
            .disabled(model.projekt.inserts.isEmpty)
        Button("Duplizieren") { model.duplizieren() }
            .keyboardShortcut("d", modifiers: .command)
            .disabled(model.selection.isEmpty)
        Button("Löschen") { model.loeschen() }
            .keyboardShortcut(.delete, modifiers: .command)
            .disabled(model.selection.isEmpty)
        Divider()
        Button("Rückmeldung der Redaktion importieren …") { ContentView.rueckmeldungPanel(model) }
            .keyboardShortcut("i", modifiers: [.command, .shift])
        Button("Alle Änderungen der Redaktion als erledigt markieren") { model.alleErledigt() }
            .disabled(model.offeneAenderungen == 0)
        Divider()
        Button("Produktionsdaten …") { model.showProduktion = true }
            .keyboardShortcut("p", modifiers: [.command, .shift])
    }
}

private struct FilmMenu: View {
    @ObservedObject var model: AppModel

    var body: some View {
        Button("Abspielen / Pause") { model.film.togglePlay() }
        Button("Rückwärts (J – mehrmals = schneller)") { model.film.shuttle(vorwaerts: false) }
            .keyboardShortcut("j", modifiers: .command)
        Button("Anhalten (K)") { model.film.pause() }
            .keyboardShortcut("k", modifiers: .command)
        Button("Vorwärts (L – mehrmals = schneller)") { model.film.shuttle(vorwaerts: true) }
            .keyboardShortcut("l", modifiers: .command)
        Divider()
        Button("1 Sekunde zurück") { model.film.step(seconds: -1) }
        Button("1 Sekunde vor") { model.film.step(seconds: 1) }
        Button("1 Bild zurück") { model.film.step(frames: -1) }
            .keyboardShortcut("j", modifiers: [.command, .option])
        Button("1 Bild vor") { model.film.step(frames: 1) }
            .keyboardShortcut("l", modifiers: [.command, .option])
        Button("5 Sekunden zurück") { model.film.step(seconds: -5) }
            .keyboardShortcut("j", modifiers: [.command, .shift])
        Button("5 Sekunden vor") { model.film.step(seconds: 5) }
            .keyboardShortcut("l", modifiers: [.command, .shift])
    }
}
