import FuFFCore
import AppKit
import SwiftUI

/// FuFF Schnittliste als Werkzeug der FuFF Tools.
@MainActor
public final class SchnittlisteModule: ObservableObject {
    let store = ProjectStore()

    public init() {}

    /// Nur wenn die Schnittliste vorne ist, gehören ihr die Pfeiltasten.
    public var isActive: Bool {
        get { store.isActive }
        set { store.isActive = newValue }
    }

    public var view: some View {
        MainView()
            .environmentObject(store)
    }

    /// Das geöffnete Projekt der Suite: Film, EDL, Kopfdaten und Spurbelegung kommen von dort
    public func verbinde(_ daten: ProjektDaten?) { store.verbinde(daten) }
    public func sichern() { store.sichernImProjekt() }

    public var newItemCommands: some View { NewItemCommands(store: store) }
    public var saveItemCommands: some View { SaveItemCommands(store: store) }
    public var playbackMenu: some View { PlaybackMenu(store: store) }
    public var rowsMenu: some View { RowsMenu(store: store) }
}

private struct NewItemCommands: View {
    @ObservedObject var store: ProjectStore

    var body: some View {
        Button("Liste leeren und neu beginnen") { store.newProject() }
        Button("Andere Schnittliste öffnen …") { store.open() }
        Divider()
        Button("Film laden …") { store.chooseFilm() }
            .keyboardShortcut("l")
        Button("EDL laden …") { store.chooseEDLs() }
            .keyboardShortcut("i")
        Button("Produktionsdaten importieren …") { store.chooseProduction() }
            .keyboardShortcut("p", modifiers: [.command, .shift])
    }
}

private struct SaveItemCommands: View {
    @ObservedObject var store: ProjectStore

    var body: some View {
        Button("Sichern") { store.save() }
            .keyboardShortcut("s")
        Button("Sichern unter …") { store.save(as: true) }
            .keyboardShortcut("s", modifiers: [.command, .shift])
        Divider()
        Button("Als Excel exportieren …") { store.exportExcel() }
            .keyboardShortcut("e")
            .disabled(store.project.rows.isEmpty)
    }
}

private struct PlaybackMenu: View {
    @ObservedObject var store: ProjectStore

    var body: some View {
        Picker("Tasten", selection: $store.tastenModus) {
            Text("±1 s / ±5 s (Pfeiltasten)").tag(ProjectStore.TastenModus.analog)
            Text("J K L wie am Schnittplatz").tag(ProjectStore.TastenModus.jkl)
        }
        .pickerStyle(.inline)
        Divider()
        Button("Abspielen / Anhalten") { store.player.togglePlay() }
            .keyboardShortcut(.space, modifiers: .option)
        if store.tastenModus == .jkl {
            Button("Rückwärts (J – mehrmals = schneller)") { store.player.shuttle(vorwaerts: false) }
                .keyboardShortcut("j", modifiers: .option)
            Button("Anhalten (K)") { store.player.pause() }
                .keyboardShortcut("k", modifiers: .option)
            Button("Vorwärts (L – mehrmals = schneller)") { store.player.shuttle(vorwaerts: true) }
                .keyboardShortcut("l", modifiers: .option)
        }
        Divider()
        Button("Voriger Schnitt (A\(store.tastenModus == .jkl ? " / ↓" : ""))") { store.springeZuSchnitt(vorwaerts: false) }
            .keyboardShortcut("a", modifiers: .option)
        Button("Nächster Schnitt (S\(store.tastenModus == .jkl ? " / ↑" : ""))") { store.springeZuSchnitt(vorwaerts: true) }
            .keyboardShortcut("s", modifiers: .option)
        Divider()
        if store.tastenModus == .analog {
            Button("1 s zurück (←)") { store.player.step(seconds: -1) }
                .keyboardShortcut(.leftArrow, modifiers: .option)
            Button("1 s vor (→)") { store.player.step(seconds: 1) }
                .keyboardShortcut(.rightArrow, modifiers: .option)
            Button("5 s vor (↑)") { store.player.step(seconds: 5) }
                .keyboardShortcut(.upArrow, modifiers: .option)
            Button("5 s zurück (↓)") { store.player.step(seconds: -5) }
                .keyboardShortcut(.downArrow, modifiers: .option)
        } else {
            Button("1 s zurück") { store.player.step(seconds: -1) }
            Button("1 s vor") { store.player.step(seconds: 1) }
            Button("Nächster Schnitt") { store.springeZuSchnitt(vorwaerts: true) }
                .keyboardShortcut(.upArrow, modifiers: .option)
            Button("Voriger Schnitt") { store.springeZuSchnitt(vorwaerts: false) }
                .keyboardShortcut(.downArrow, modifiers: .option)
        }
        Button("1 Bild zurück\(store.tastenModus == .jkl ? " (←)" : "")") {
            store.player.pause(); store.player.seek(frame: max(0, store.playheadFrame - store.project.filmStart - 1), fps: store.project.fps)
        }
            .keyboardShortcut(.leftArrow, modifiers: [.option, .shift])
        Button("1 Bild vor\(store.tastenModus == .jkl ? " (→)" : "")") {
            store.player.pause(); store.player.seek(frame: store.playheadFrame - store.project.filmStart + 1, fps: store.project.fps)
        }
            .keyboardShortcut(.rightArrow, modifiers: [.option, .shift])
        Divider()
        Button("Tempo 1×") { store.player.speed = 1 }
            .keyboardShortcut("1", modifiers: .option)
        Button("Tempo 2×") { store.player.speed = 2 }
            .keyboardShortcut("2", modifiers: .option)
        Button("Tempo 10×") { store.player.speed = 10 }
            .keyboardShortcut("3", modifiers: .option)
    }
}

private struct RowsMenu: View {
    @ObservedObject var store: ProjectStore

    var body: some View {
        Button("Schnitt hier") { store.cutHere() }
            .keyboardShortcut(.return, modifiers: .command)
        Button("Letzten Schnitt 1 Bild früher") { store.nudgeCut(frames: -1) }
            .keyboardShortcut(.leftArrow, modifiers: .control)
        Button("Letzten Schnitt 1 Bild später") { store.nudgeCut(frames: 1) }
            .keyboardShortcut(.rightArrow, modifiers: .control)
        Button("Letzten Schnitt 1 s früher") { store.nudgeCut(frames: -store.project.fps) }
            .keyboardShortcut(.leftArrow, modifiers: [.control, .shift])
        Button("Letzten Schnitt 1 s später") { store.nudgeCut(frames: store.project.fps) }
            .keyboardShortcut(.rightArrow, modifiers: [.control, .shift])
        Button("Letzte Zeile bis Filmende") { store.project.letzteZeileBisFilmende() }
            .disabled(store.project.rows.isEmpty || store.project.filmEnde == nil)
        Divider()
        Button("OT einsetzen") { store.insertOT() }
            .keyboardShortcut("o", modifiers: .control)
        Button("Wie vorige Zeile") { store.copyPrevious() }
            .keyboardShortcut("d")
        Menu("Quelle") {
            ForEach(Array(store.project.categories.prefix(9).enumerated()), id: \.offset) { i, c in
                Button("V\(c.track) · \(c.name)") { store.setQuelle(i) }
                    .keyboardShortcut(KeyEquivalent(Character("\(i + 1)")), modifiers: .control)
            }
        }
        Divider()
        Button("Zusammenfassen") { store.mergeSelection() }
            .keyboardShortcut("j")
            .disabled(store.selection.count < 2)
        Button("An EDL-Schnitten teilen") { store.splitSelection() }
            .keyboardShortcut("j", modifiers: [.command, .shift])
            .disabled(store.selection.isEmpty)
        Button("Wo die Quelle wechselt trennen") { store.splitBySource(all: store.selection.isEmpty) }
            .help("z. B. einen Archivschnitt mitten in einer Szene als eigene Zeile herausnehmen")
        Button("Zeile löschen") { store.removeSelection() }
            .disabled(store.selection.isEmpty)
        Divider()
        Button("Zeilen aus der EDL bilden …") { store.zeilenAusProjektEDL() }
            .help("Aus der EDL der aktuellen Fassung je Einstellung eine Zeile bilden – sonst schreibst du die Zeilen selbst mit Enter")
        Button("Spuren & Regeln …") { store.showSettings = true }
            .keyboardShortcut(",", modifiers: [.command, .option])
    }
}
