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
    /// Namen der Personen beim letzten Wechsel des Werkzeugs (um Umbenennungen im Projekt zu erkennen)
    private var personenStand: [UUID: String] = [:]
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
        personenStand = Dictionary(neu.projekt.personen.map { ($0.id, $0.name) }, uniquingKeysWith: { a, _ in a })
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

    // MARK: Personen umbenennen

    /// Umbenennungen sammeln und im Projekt wirksam machen (beim Wechsel des Werkzeugs):
    /// in der Personenliste des Projekts geändert, oder in einem Werkzeug (`ausWerkzeugen`) – dort zählt eine Änderung
    /// nur, wenn der alte Name eine Person des Projekts ist. Liefert alle neuen Umbenennungen; die Werkzeuge übernehmen sie.
    @discardableResult
    func umbenennungenUebernehmen(ausWerkzeugen: [Umbenennung]) -> [Umbenennung] {
        guard var p = ordner?.projekt else { return [] }
        var neu: [Umbenennung] = []
        // 1. In der Personenliste umbenannt
        for person in p.personen {
            if let alt = personenStand[person.id], !alt.isEmpty, !person.name.isEmpty, alt != person.name {
                neu.append(Umbenennung(alt: alt, neu: person.name))
            }
        }
        // 2. In einem Werkzeug umbenannt: die Person im Projekt folgt
        for u in ausWerkzeugen where !u.alt.isEmpty && !u.neu.isEmpty && u.alt != u.neu {
            guard let i = p.personen.firstIndex(where: { u.name($0.name) != nil }) else { continue }
            // gibt es den neuen Namen schon als Person, bleibt es bei der vorhandenen (kein Doppel)
            if p.personen.contains(where: { $0.name.lowercased() == u.neu.lowercased() }) { neu.append(u); continue }
            p.personen[i].name = u.neu
            neu.append(u)
        }
        if !neu.isEmpty {
            var log = (p.umbenennungen ?? []) + neu
            if log.count > 200 { log.removeFirst(log.count - 200) }
            p.umbenennungen = log
            ordner?.projekt = p
        }
        personenStand = Dictionary(p.personen.map { ($0.id, $0.name) }, uniquingKeysWith: { a, _ in a })
        return neu
    }

    /// Personen, die in einem Werkzeug (z. B. der Insertliste) angelegt wurden, als Protagonist/innen ins Projekt
    func protagonistenUebernehmen(_ neu: [(name: String, funktion: String)]) {
        guard var p = ordner?.projekt else { return }
        let da = Set(p.personen.map { $0.name.lowercased() })
        let dazu = neu.filter { !da.contains($0.name.lowercased()) }
        guard !dazu.isEmpty else { return }
        let neuePersonen = dazu.map { Person(name: $0.name, rolle: .protagonist, funktion: $0.funktion) }
        p.personen += neuePersonen
        for n in neuePersonen { personenStand[n.id] = n.name }
        ordner?.projekt = p
    }

    /// Fertiges Transkript aus der Transkription der Suite ins Projekt schreiben
    func transkriptUebernehmen(_ daten: Data, dateiname: String) {
        guard ordner != nil else { return }
        do { try ordner?.transkriptSchreiben(daten, dateiname: dateiname) } catch { meldung = error.localizedDescription }
    }

    /// Wer im Film-Transkript einen Namen bekommen hat, steht danach auch in der Personenliste (als Protagonist/in).
    /// Wird beim Wechsel des Werkzeugs aufgerufen – nicht bei jedem Tastendruck, sonst käme „Anna H“ in die Liste.
    func protagonistenAusTranskript() {
        guard let o = ordner, let rel = o.projekt.transkriptDatei,
              let daten = try? Data(contentsOf: o.absolut(rel)) else { return }
        protagonistenUebernehmen(Self.sprecherNamen(daten))
    }

    /// Benannte Sprecher aus der Transkript-CSV (Start;Ende;Sprecher;Text): „Name, Funktion“ wird geteilt.
    /// Ohne „Sprecher 3“ u. ä., ohne OFF-Stimme, ohne „ohne Insert“ und ohne Namen, die im Team stehen.
    static func sprecherNamen(_ daten: Data) -> [(name: String, funktion: String)] {
        guard let text = String(data: daten, encoding: .utf8) else { return [] }
        var gesehen = Set<String>()
        var out: [(String, String)] = []
        for zeile in text.components(separatedBy: .newlines).dropFirst() {
            // drittes Feld; Felder sind in Anführungszeichen, "" steht für ein Anführungszeichen
            let teile = zeile.components(separatedBy: ";")
            guard teile.count >= 4 else { continue }
            var label = teile[2].trimmingCharacters(in: .whitespaces)
            if label.hasPrefix("\""), label.hasSuffix("\""), label.count >= 2 { label = String(label.dropFirst().dropLast()) }
            label = label.replacingOccurrences(of: "\"\"", with: "\"").trimmingCharacters(in: .whitespaces)
            let klein = label.lowercased()
            guard !label.isEmpty,
                  klein.range(of: #"^(sprecher|speaker|person|spk)\s*\d+$"#, options: .regularExpression) == nil,
                  !["off", "off stimme", "off-stimme", "sprecher", "sprecherin", "ohne insert", "ohne namen"].contains(klein)
            else { continue }
            let teil = label.split(separator: ",", maxSplits: 1).map { $0.trimmingCharacters(in: .whitespaces) }
            guard let name = teil.first, !name.isEmpty, gesehen.insert(name.lowercased()).inserted else { continue }
            out.append((name, teil.count > 1 ? teil[1] : ""))
        }
        return out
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
