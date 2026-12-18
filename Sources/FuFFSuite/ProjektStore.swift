import AppKit
import FuFFCore
import SwiftUI
import UniformTypeIdentifiers

/// Das geöffnete Projekt der Suite. Änderungen werden kurz danach automatisch gesichert.
@MainActor
final class ProjektStore: ObservableObject {
    @Published var ordner: ProjektOrdner? {
        didSet {
            if let neu = ordner, let alt = oldValue, neu.url == alt.url, neu.projekt != alt.projekt {
                planeSpeichern()
            }
        }
    }
    /// Ohne Projekt mit den Werkzeugen arbeiten (Übergang, bis alle Listen das Projekt nutzen)
    @Published var ohneProjekt = false
    @Published var meldung = ""
    @Published private(set) var zuletzt: [URL] = []

    private var speicherAuftrag: Task<Void, Never>?
    private static let zuletztKey = "suite.zuletztProjekte"
    private static let firmaKey = "suite.firmenangaben"

    init() {
        zuletzt = (UserDefaults.standard.stringArray(forKey: Self.zuletztKey) ?? [])
            .map { URL(fileURLWithPath: $0) }
            .filter { FileManager.default.fileExists(atPath: $0.appendingPathComponent(ProjektOrdner.datei).path) }
    }

    var titel: String {
        guard let p = ordner?.projekt else { return "" }
        return p.produktion.sendetitel.isEmpty ? (ordner?.url.deletingPathExtension().lastPathComponent ?? "") : p.produktion.sendetitel
    }

    // MARK: Anlegen, Öffnen, Schließen

    func neuesProjektWaehlen() {
        let panel = NSSavePanel()
        panel.title = "Neues Projekt"
        panel.message = "Name des Films und Ort des Projektordners wählen. EDLs, Transkript und Exporte kommen in diesen Ordner."
        panel.prompt = "Anlegen"
        panel.nameFieldLabel = "Titel:"
        panel.nameFieldStringValue = ""
        panel.canCreateDirectories = true
        guard panel.runModal() == .OK, let u = panel.url else { return }
        var titel = u.lastPathComponent
        if titel.hasSuffix("." + ProjektOrdner.endung) { titel = String(titel.dropLast(ProjektOrdner.endung.count + 1)) }
        do {
            let neu = try ProjektOrdner.anlegen(in: u.deletingLastPathComponent(), titel: titel, vorlage: firmenangaben)
            setze(neu)
        } catch {
            meldung = error.localizedDescription
        }
    }

    func projektOeffnenWaehlen() {
        let panel = NSOpenPanel()
        panel.title = "Projekt öffnen"
        panel.message = "Einen Projektordner (.\(ProjektOrdner.endung)) wählen."
        panel.prompt = "Öffnen"
        panel.canChooseDirectories = true
        panel.canChooseFiles = true
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let u = panel.url else { return }
        oeffnen(u)
    }

    func oeffnen(_ url: URL) {
        // Auch die projekt.json im Ordner darf gewählt werden
        let ordnerURL = url.lastPathComponent == ProjektOrdner.datei ? url.deletingLastPathComponent() : url
        do {
            setze(try ProjektOrdner.oeffnen(ordnerURL))
        } catch {
            meldung = error.localizedDescription
        }
    }

    func schliessen() {
        jetztSpeichern()
        ordner = nil
        ohneProjekt = false
    }

    private func setze(_ neu: ProjektOrdner) {
        jetztSpeichern()
        ordner = neu
        ohneProjekt = false
        meldung = ""
        merkeZuletzt(neu.url)
    }

    private func merkeZuletzt(_ url: URL) {
        var liste = zuletzt.filter { $0.standardizedFileURL != url.standardizedFileURL }
        liste.insert(url, at: 0)
        zuletzt = Array(liste.prefix(8))
        UserDefaults.standard.set(zuletzt.map(\.path), forKey: Self.zuletztKey)
    }

    // MARK: Film, Fassungen, Transkript

    func filmVerknuepfen() {
        let panel = NSOpenPanel()
        panel.title = "Film verknüpfen"
        panel.message = "Den Film wählen. Er wird nur verknüpft, nicht kopiert."
        panel.allowedContentTypes = [.movie, .audiovisualContent]
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let u = panel.url else { return }
        ordner?.projekt.filmPfad = u.path
    }

    func transkriptWaehlen() {
        let panel = NSOpenPanel()
        panel.title = "Transkript"
        panel.message = "Das Transkript als CSV aus FuFF Transcribe wählen. Es wird in den Projektordner kopiert."
        panel.allowedContentTypes = [.commaSeparatedText, .plainText]
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let u = panel.url else { return }
        do { try ordner?.transkriptSetzen(u) } catch { meldung = error.localizedDescription }
    }

    /// Personen, die in einem Werkzeug (z. B. der Insertliste) angelegt wurden, als Protagonist/innen ins Projekt
    func protagonistenUebernehmen(_ neu: [(name: String, funktion: String)]) {
        guard var p = ordner?.projekt else { return }
        let da = Set(p.personen.map { $0.name.lowercased() })
        let dazu = neu.filter { !da.contains($0.name.lowercased()) }
        guard !dazu.isEmpty else { return }
        p.personen += dazu.map { Person(name: $0.name, rolle: .protagonist, funktion: $0.funktion) }
        ordner?.projekt = p
    }

    /// Fertiges Transkript aus der Transkription der Suite ins Projekt schreiben
    func transkriptUebernehmen(_ daten: Data, dateiname: String) {
        guard ordner != nil else { return }
        do { try ordner?.transkriptSchreiben(daten, dateiname: dateiname) } catch { meldung = error.localizedDescription }
    }

    func edlsWaehlen() -> [URL] {
        let panel = NSOpenPanel()
        panel.title = "EDL wählen"
        panel.message = "Eine oder mehrere EDLs (CMX3600) wählen – bei mehreren Bildspuren meist eine je Spur."
        panel.allowsMultipleSelection = true
        panel.canChooseFiles = true
        guard panel.runModal() == .OK else { return [] }
        return panel.urls
    }

    @discardableResult
    func fassungHinzufuegen(name: String, edls: [URL], bildrate: FrameRate) -> Fassung? {
        do {
            return try ordner?.fassungHinzufuegen(name: name, edls: edls, bildrate: bildrate)
        } catch {
            meldung = error.localizedDescription
            return nil
        }
    }

    func belegteSpuren(_ fassung: Fassung) -> [SpurInfo] {
        // Wird beim Zeichnen aufgerufen: hier keine Meldung setzen, die Ansicht zeigt „keine Spuren“
        (try? ordner?.belegteSpuren(fassung)) ?? []
    }

    /// Für noch nicht zugeordnete Spuren den Vorschlag eintragen
    func spurenVorschlagen(_ fassung: Fassung) {
        guard var p = ordner?.projekt else { return }
        for s in belegteSpuren(fassung) where p.spurbelegung[s.spur] == nil {
            if let v = SpurKategorie.vorschlag(spur: s.spur, beispiele: s.beispiele) { p.spurbelegung[s.spur] = v }
        }
        ordner?.projekt = p
    }

    // MARK: Sichern

    private func planeSpeichern() {
        speicherAuftrag?.cancel()
        speicherAuftrag = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 600_000_000)
            if Task.isCancelled { return }
            self?.jetztSpeichern()
        }
    }

    func jetztSpeichern() {
        speicherAuftrag?.cancel()
        speicherAuftrag = nil
        guard var o = ordner else { return }
        // Kopffelder (Regie, Produzent …) aus der Personenliste – ohne erneutes Auslösen des Sicherns
        o.projekt.personenInProduktionsdaten()
        do {
            try o.speichern()
            if o.projekt != ordner?.projekt { ordnerOhneSichern(o) }
            merkeFirma(o.projekt.produktion)
        } catch {
            meldung = "Sichern fehlgeschlagen: \(error.localizedDescription)"
        }
    }

    private func ordnerOhneSichern(_ o: ProjektOrdner) {
        speicherAuftrag?.cancel()
        ordner = o
        speicherAuftrag?.cancel()
        speicherAuftrag = nil
    }

    // MARK: Firmenangaben (für jedes neue Projekt vorausgefüllt)

    private var firmenangaben: Produktionsdaten {
        if let d = UserDefaults.standard.data(forKey: Self.firmaKey),
           let p = try? JSONDecoder().decode(Produktionsdaten.self, from: d) {
            return p
        }
        return Produktionsdaten.lastUsed().nurFirma
    }

    private func merkeFirma(_ p: Produktionsdaten) {
        if let d = try? JSONEncoder().encode(p.nurFirma) { UserDefaults.standard.set(d, forKey: Self.firmaKey) }
    }
}
