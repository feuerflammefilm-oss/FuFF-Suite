import FuFFCore
import AppKit
import Foundation
import SwiftUI

@MainActor
final class AppModel: ObservableObject {
    @Published var projekt = InsertProjekt() {
        didSet { if !loading { dirty = true; autosave() } }
    }
    @Published var selection: Set<Insert.ID> = []
    @Published var projectURL: URL?
    /// Welche Projektdateien schon übernommen sind (Kennung je Art) – damit nichts doppelt geladen wird
    var angewendet: [String: String] = [:]
    /// Namen aus dem Projekt, die nicht in die Insertliste gehören (Team, z. B. die Sprecherin) – klein geschrieben
    var nichtInsert: Set<String> = []
    /// Alle Personennamen des Projekts (klein) – um neue Personen der Liste ans Projekt zu melden
    var projektNamen: Set<String> = []
    /// Personen des Projekts (Name, Funktion) – zur Auswahl beim Anlegen eines Eintrags
    @Published var projektPersonen: [(name: String, funktion: String)] = []
    /// Namen der Personen-Einträge beim letzten Abgleich (um Umbenennungen zu erkennen)
    var namenStand: [UUID: String] = [:]
    @Published var dirty = false
    @Published var message: String?
    @Published var showProduktion = false
    /// Wird nach „+ Person“ usw. gesetzt, damit das Namensfeld den Fokus bekommt
    @Published var focusRequest = 0
    /// Für einen Editor, der erst erscheint (vorher war nichts markiert)
    var focusPending = false
    /// Film geladen (eigene Eigenschaft, damit Menüs nicht bei jedem Bild neu gezeichnet werden)
    @Published private(set) var hasFilm = false
    let film = FilmPlayer()
    private var loading = false

    private static let autosaveKey = "letzteInsertliste"

    init() {
        loading = true
        projekt.produktion = Produktionsdaten.lastUsed().nurFirma
        loading = false
    }

    // MARK: Abgeleitet

    var rate: FrameRate { projekt.rate }
    var liste: [Insert] { projekt.sortiert }
    var hasContent: Bool { !projekt.inserts.isEmpty || hasFilm }
    var canResume: Bool { UserDefaults.standard.data(forKey: Self.autosaveKey) != nil }

    /// Für ProduktionSheet (gemeinsam mit den anderen FuFF-Tools)
    var produktion: Produktionsdaten {
        get { projekt.produktion }
        set {
            let alt = projekt.produktion
            projekt.produktion = newValue
            newValue.rememberAsLastUsed()
            // Aus einer .fuffprod mit Film/EDL: gleich mitladen
            if newValue.filmPfad != alt.filmPfad || newValue.edlPfad != alt.edlPfad { ladeGemeinsameDateien() }
        }
    }

    var windowTitle: String {
        let name = projectURL?.deletingPathExtension().lastPathComponent
            ?? (projekt.produktion.sendetitel.isEmpty ? "FuFF Insertliste" : "Insertliste \(projekt.produktion.sendetitel)")
        return dirty && !projekt.inserts.isEmpty ? "\(name) – bearbeitet" : name
    }

    /// Aktuelle Filmposition als Band-Timecode (Frames)
    var aktuellerTC: Int {
        projekt.startFrames + Int((film.seconds * rate.fps).rounded())
    }

    func sekunden(_ tc: Int) -> Double { Double(tc - projekt.startFrames) / rate.fps }

    // MARK: Tastatur

    private var keyMonitor: Any?
    /// In der FuFF Tools: false, solange ein anderes Werkzeug vorne ist.
    var isActive = true

    /// ← → 1 Sekunde, ↑ ↓ 5 Sekunden, J K L (mehrmals = schneller) und Leertaste – immer, außer beim Tippen.
    /// Esc beendet das Tippen (dann gehen die Pfeiltasten wieder an den Film).
    func installKeyMonitor() {
        guard keyMonitor == nil else { return }
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, self.isActive, let win = NSApp.keyWindow, !win.isSheet, win.attachedSheet == nil else { return event }
            let mods = event.modifierFlags.intersection([.command, .option, .control, .shift])
            guard mods.isEmpty else { return event }
            let tippt = (win.firstResponder as? NSTextView)?.isEditable == true
            if tippt {
                if event.keyCode == 53 { win.makeFirstResponder(nil); return nil }   // Esc
                return event
            }
            guard self.hasFilm else { return event }
            switch event.keyCode {
            case 123: self.film.step(seconds: -1)          // ←
            case 124: self.film.step(seconds: 1)           // →
            case 126: self.film.step(seconds: 5)           // ↑
            case 125: self.film.step(seconds: -5)          // ↓
            case 49: self.film.togglePlay()                // Leertaste
            default:
                switch event.charactersIgnoringModifiers?.lowercased() {
                case "j": self.film.shuttle(vorwaerts: false)
                case "k": self.film.pause()
                case "l": self.film.shuttle(vorwaerts: true)
                default: return event
                }
            }
            return nil
        }
    }

    // MARK: Einträge

    /// Neuer Eintrag, noch nicht in der Liste: erst ausfüllen, an die Stelle fahren, dann „Jetzt erstellen“.
    @Published var entwurf = Insert()
    /// Timecode für den Entwurf, wenn kein Film geladen ist (von Hand eingegeben)
    @Published var entwurfTC: Int? = nil

    /// Neuen Eintrag beginnen (⌘1/⌘2/⌘3): Markierung aufheben, Art setzen, Namensfeld bekommt den Fokus.
    func neu(_ art: InsertArt) {
        selection = []
        entwurf.art = art
        focusPending = true
        focusRequest += 1
    }

    /// Neue Person aus dem Projekt: Name und Funktion sind schon ausgefüllt – an die Stelle fahren, „Jetzt erstellen“.
    func neuePerson(_ name: String, _ funktion: String) {
        selection = []
        entwurf = Insert(art: .person, zeile1: name, zeile2: funktion)
        focusPending = true
        focusRequest += 1
    }

    var kannErstellen: Bool { !entwurf.isEmpty }

    /// Entwurf mit dem aktuellen Timecode in die Liste übernehmen.
    func erstellen() {
        guard kannErstellen else { return }
        var e = entwurf
        e.id = UUID()
        e.zeile1 = e.zeile1.trimmingCharacters(in: .whitespaces)
        e.zeile2 = e.zeile2.trimmingCharacters(in: .whitespaces)
        e.tc = hasFilm ? aktuellerTC : entwurfTC
        projekt.inserts.append(e)
        zuletztErstellt = e.id
        entwurf = Insert(art: e.art)
        entwurfTC = nil
        // Fokus aus dem Textfeld nehmen, damit die Pfeiltasten gleich wieder den Film bewegen
        NSApp.keyWindow?.makeFirstResponder(nil)
    }
    /// Zum kurzen Hervorheben in der Liste
    @Published var zuletztErstellt: Insert.ID?

    /// Film an einen von Hand eingegebenen Timecode setzen
    @discardableResult
    func springe(zuText text: String) -> Bool {
        guard let tc = projekt.parseTC(text) else { return false }
        if hasFilm { film.seek(seconds: sekunden(tc)) } else { entwurfTC = tc }
        return true
    }

    func binding(_ id: Insert.ID) -> Binding<Insert>? {
        guard projekt.inserts.contains(where: { $0.id == id }) else { return nil }
        return Binding(
            get: { [weak self] in self?.projekt.inserts.first { $0.id == id } ?? Insert() },
            set: { [weak self] v in
                guard let self, let i = self.projekt.inserts.firstIndex(where: { $0.id == id }) else { return }
                if self.projekt.inserts[i] != v { self.projekt.inserts[i] = v }
            })
    }

    /// Timecode der markierten Einträge auf die aktuelle Filmposition setzen.
    func tcUebernehmen() {
        guard hasFilm, !selection.isEmpty else { return }
        let tc = aktuellerTC
        var p = projekt
        for i in p.inserts.indices where selection.contains(p.inserts[i].id) { p.inserts[i].tc = tc }
        projekt = p
    }

    /// Timecodes um Sekunden verschieben (z. B. +6 bei neuem Vorspann) – markierte Einträge, sonst alle.
    func verschieben(sekunden: Double) {
        let d = Int((sekunden * rate.fps).rounded())
        guard d != 0 else { return }
        var p = projekt
        var n = 0
        for i in p.inserts.indices where selection.isEmpty || selection.contains(p.inserts[i].id) {
            if let t = p.inserts[i].tc { p.inserts[i].tc = max(0, t + d); n += 1 }
        }
        projekt = p
        message = "\(n) Einträge um \(sekunden > 0 ? "+" : "")\(String(format: "%g", sekunden)) s verschoben."
    }

    func verschiebenFragen() {
        let a = NSAlert()
        a.messageText = selection.isEmpty ? "Alle Timecodes verschieben" : "\(selection.count) markierte Timecodes verschieben"
        a.informativeText = "Sekunden eingeben: +6 = später (z. B. neuer Vorspann), -6 = früher. Auch mm:ss, z. B. +1:30."
        let f = NSTextField(frame: NSRect(x: 0, y: 0, width: 200, height: 24))
        f.placeholderString = "+6"
        a.accessoryView = f
        a.addButton(withTitle: "Verschieben")
        a.addButton(withTitle: "Abbrechen")
        a.window.initialFirstResponder = f
        guard a.runModal() == .alertFirstButtonReturn else { return }
        var t = f.stringValue.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")
        var vz = 1.0
        if t.hasPrefix("-") || t.hasPrefix("−") { vz = -1; t.removeFirst() } else if t.hasPrefix("+") { t.removeFirst() }
        var s = 0.0
        for teil in t.split(separator: ":") {
            guard let v = Double(teil.trimmingCharacters(in: .whitespaces)) else { message = "„\(f.stringValue)“ ist keine Zeitangabe."; return }
            s = s * 60 + v
        }
        verschieben(sekunden: vz * s)
    }

    // MARK: Rückmeldung der Redaktion

    /// Von der Redaktion bearbeitete Word-Datei wieder einlesen; Änderungen werden markiert.
    func importRueckmeldung(_ url: URL) throws -> String {
        var p = projekt
        let b = try p.rueckmeldung(lines: DocxReader.lines(url))
        let war = projekt.inserts.isEmpty
        projekt = p
        selection = []
        if war { return "Rückmeldung \(url.lastPathComponent): \(p.inserts.count) Einträge übernommen." }
        return "Rückmeldung \(url.lastPathComponent): " + b.text
    }

    var offeneAenderungen: Int { projekt.inserts.filter { !$0.aenderung.isEmpty }.count + (projekt.abspannAenderung.isEmpty ? 0 : 1) }

    func erledigt(_ id: Insert.ID) {
        guard let i = projekt.inserts.firstIndex(where: { $0.id == id }) else { return }
        projekt.inserts[i].aenderung = ""
    }

    func alleErledigt() {
        var p = projekt
        for i in p.inserts.indices { p.inserts[i].aenderung = "" }
        p.abspannAenderung = ""
        projekt = p
    }

    func abspannTCSetzen() {
        guard hasFilm else { return }
        projekt.abspannTC = aktuellerTC
    }

    func loeschen() {
        guard !selection.isEmpty else { return }
        let next = nachbar(nach: selection)
        projekt.inserts.removeAll { selection.contains($0.id) }
        selection = next.map { Set([$0]) } ?? []
    }

    private func nachbar(nach ids: Set<Insert.ID>) -> Insert.ID? {
        let l = liste
        guard let last = l.lastIndex(where: { ids.contains($0.id) }) else { return nil }
        if let n = l[(last + 1)...].first(where: { !ids.contains($0.id) }) { return n.id }
        return l[..<last].last(where: { !ids.contains($0.id) })?.id
    }

    func duplizieren() {
        let neu = liste.filter { selection.contains($0.id) }.map { e -> Insert in
            var c = e; c.id = UUID(); if hasFilm { c.tc = aktuellerTC }; return c
        }
        guard !neu.isEmpty else { return }
        projekt.inserts += neu
        selection = Set(neu.map(\.id))
    }

    /// Film an den Timecode des Eintrags setzen
    func springe(zu id: Insert.ID) {
        guard hasFilm, let e = projekt.inserts.first(where: { $0.id == id }), let tc = e.tc else { return }
        film.seek(seconds: sekunden(tc))
    }

    // MARK: Film, EDL, Transkript

    func open(_ urls: [URL]) {
        if let proj = urls.first(where: { $0.pathExtension.lowercased() == InsertProjekt.fileExtension }) {
            openProject(proj); return
        }
        var done: [String] = [], fails: [String] = []
        for u in urls {
            let ext = u.pathExtension.lowercased()
            if FilmPlayer.videoExtensions.contains(ext) {
                loadFilm(u); done.append("Film: \(u.lastPathComponent)")
            } else if ext == "edl" || ext == "txt" {
                do { try loadEDL(u); done.append("EDL: \(u.lastPathComponent)") }
                catch { fails.append(error.localizedDescription) }
            } else if ext == "csv" || ext == "tsv" {
                do { done.append(try importTranskript(u)) }
                catch { fails.append(error.localizedDescription) }
            } else if ext == "docx" {
                do { done.append(try importRueckmeldung(u)) }
                catch { fails.append("\(u.lastPathComponent): \(error.localizedDescription)") }
            } else if ext == Produktionsdaten.fileExtension {
                do { produktion = try Produktionsdaten.load(from: u); done.append("Produktionsdaten: \(u.lastPathComponent)") }
                catch { fails.append("\(u.lastPathComponent): \(error.localizedDescription)") }
            } else {
                fails.append("\(u.lastPathComponent): unbekannter Dateityp")
            }
        }
        if !fails.isEmpty || done.contains(where: { $0.hasPrefix("Transkript") || $0.hasPrefix("Rückmeldung") }) {
            message = (done + fails).joined(separator: "\n")
        }
    }

    func loadFilm(_ url: URL) {
        Task {
            do {
                let info = try await film.load(url)
                hasFilm = true
                var p = projekt
                p.filmPfad = url.path
                p.produktion.filmPfad = url.path
                if let fps = info.fps, let r = Self.passendeRate(fps) { p.bildrate = r.label }
                if let start = info.startFrames {
                    p.filmStartTC = TCFormat.string(start, rate: p.rate)
                }
                if info.dauer > 0 { p.laengeSekunden = info.dauer }
                projekt = p
                p.produktion.rememberAsLastUsed()
            } catch {
                message = "Film „\(url.lastPathComponent)“ konnte nicht geöffnet werden: \(error.localizedDescription)"
            }
        }
    }

    static func passendeRate(_ fps: Double) -> FrameRate? {
        FrameRate.all.min { abs($0.fps - fps) < abs($1.fps - fps) }.flatMap { abs($0.fps - fps) < 0.05 ? $0 : nil }
    }

    /// EDL: Film-Start-Timecode (erster Record-In, auf die volle Stunde gerundet) und Länge.
    func loadEDL(_ url: URL) throws {
        var p = projekt
        let rate = hasFilm ? p.rate : EDLParser.suggestedRate(url)
        let f = try EDLParser.parse(url, rate: rate)
        guard let first = f.events.map(\.recordIn).min(), let last = f.events.map(\.recordOut).max() else {
            throw TranscriptError.format("\(url.lastPathComponent): keine Ereignisse gefunden – ist das eine CMX3600-EDL?")
        }
        let hour = 3600 * rate.nominal
        let full = (first / hour) * hour
        let start = first - full <= 120 * rate.nominal ? full : first
        p.bildrate = rate.label
        p.edlPfad = url.path
        p.produktion.edlPfad = url.path
        // Hat der Film eine eigene Timecode-Spur, bleibt die maßgeblich.
        if !hasFilm || p.startFrames == 0 { p.filmStartTC = TCFormat.string(start, rate: rate) }
        if p.laengeSekunden == nil || !hasFilm { p.laengeSekunden = Double(last - start) / rate.fps }
        projekt = p
        p.produktion.rememberAsLastUsed()
    }

    /// Benannte Personen aus FuFF Transcribe (CSV) als Einträge übernehmen – nur, wer noch nicht in der Liste steht.
    func importTranskript(_ url: URL) throws -> String {
        let utts = try TranscriptCSV.parse(url)
        let gefunden = TranskriptPersonen.personen(utts)
        let vorhanden = Set(projekt.inserts.filter { $0.art == .person }.map { $0.zeile1.lowercased() })
        var neu: [Insert] = []
        var p = projekt
        for g in gefunden where !nichtInsert.contains(g.name.lowercased()) {
            let tc = p.startFrames + Int((g.zeit * rate.fps).rounded())
            if vorhanden.contains(g.name.lowercased()) {
                // Schon in der Liste (z. B. aus dem Projekt), aber noch ohne Timecode: erster Auftritt im Transkript
                for i in p.inserts.indices where p.inserts[i].art == .person
                    && p.inserts[i].zeile1.lowercased() == g.name.lowercased() && p.inserts[i].tc == nil {
                    p.inserts[i].tc = tc
                    if p.inserts[i].zeile2.isEmpty { p.inserts[i].zeile2 = g.funktion }
                }
                continue
            }
            neu.append(Insert(art: .person, tc: tc, zeile1: g.name, zeile2: g.funktion,
                              bemerkung: g.funktion.isEmpty ? "Funktion fehlt" : ""))
        }
        p.inserts += neu
        projekt = p
        if gefunden.isEmpty {
            return "Transkript \(url.lastPathComponent): keine benannten Personen (in FuFF Transcribe Sprecher umbenennen, z. B. „Anna Huber, Entomologin“)."
        }
        return "Transkript \(url.lastPathComponent): \(neu.count) Person(en) übernommen"
            + (gefunden.count > neu.count ? ", \(gefunden.count - neu.count) standen schon in der Liste." : ".")
            + " Timecode = erstes Wort im Transkript – bitte an die Bauchbinde anpassen."
    }

    /// Film/EDL aus den gemeinsamen Produktionsdaten laden, falls noch nichts geladen ist.
    func ladeGemeinsameDateien() {
        let fm = FileManager.default
        if !hasFilm, let f = projekt.produktion.filmPfad ?? projekt.filmPfad, fm.fileExists(atPath: f) {
            loadFilm(URL(fileURLWithPath: f))
        }
        if projekt.edlPfad == nil, let e = projekt.produktion.edlPfad, fm.fileExists(atPath: e) {
            try? loadEDL(URL(fileURLWithPath: e))
        }
    }

    func setStartTC(_ text: String) -> Bool {
        guard let f = TCFormat.parse(text, rate: rate) else { return false }
        let alt = projekt.startFrames
        var p = projekt
        p.filmStartTC = TCFormat.string(f, rate: rate)
        // Einträge bleiben an derselben Filmstelle
        let delta = f - alt
        if delta != 0 { for i in p.inserts.indices { if let t = p.inserts[i].tc { p.inserts[i].tc = t + delta } } }
        projekt = p
        return true
    }

    // MARK: Projekt

    func openProject(_ url: URL) {
        do {
            let p = try InsertProjekt.load(from: url)
            film.unload()
            hasFilm = false
            loading = true
            projekt = p
            loading = false
            projectURL = url
            dirty = false
            selection = []
            if let f = p.filmPfad, FileManager.default.fileExists(atPath: f) { loadFilm(URL(fileURLWithPath: f)) }
            else if p.filmPfad != nil { message = "Der Film wurde nicht gefunden: \(p.filmPfad!)\nBitte neu laden (Film hineinziehen)." }
        } catch {
            loading = false
            message = "„\(url.lastPathComponent)“ konnte nicht gelesen werden: \(error.localizedDescription)"
        }
    }

    func resume() {
        guard let d = UserDefaults.standard.data(forKey: Self.autosaveKey) else { return }
        let dec = JSONDecoder(); dec.dateDecodingStrategy = .iso8601
        guard let p = try? dec.decode(InsertProjekt.self, from: d) else { return }
        loading = true
        projekt = p
        loading = false
        dirty = true
        if let f = p.filmPfad, FileManager.default.fileExists(atPath: f) { loadFilm(URL(fileURLWithPath: f)) }
    }

    private func autosave() {
        let enc = JSONEncoder(); enc.dateEncodingStrategy = .iso8601
        if let d = try? enc.encode(projekt) { UserDefaults.standard.set(d, forKey: Self.autosaveKey) }
    }

    func closeAll() {
        film.unload()
        hasFilm = false
        loading = true
        var p = InsertProjekt()
        p.produktion = Produktionsdaten.lastUsed().nurFirma
        projekt = p
        loading = false
        projectURL = nil; dirty = false; selection = []
    }

    func saveProject(to url: URL) -> Bool {
        do {
            try projekt.save(to: url)
            projectURL = url; dirty = false
            return true
        } catch {
            message = "Sichern fehlgeschlagen: \(error.localizedDescription)"
            return false
        }
    }

    func export(to url: URL) {
        do {
            try DocxExport.write(projekt, to: url)
            let ohneTC = projekt.inserts.filter { $0.tc == nil && !$0.isEmpty }.count
            let ohneFunktion = projekt.inserts.filter { $0.art == .person && !$0.zeile1.isEmpty && $0.zeile2.isEmpty }.count
            var m = "Gespeichert: \(url.lastPathComponent)"
            if ohneTC > 0 { m += "\n\(ohneTC) Einträge haben noch keinen Timecode." }
            if ohneFunktion > 0 { m += "\n\(ohneFunktion) Personen haben keine Funktion." }
            message = m
            NSWorkspace.shared.activateFileViewerSelecting([url])
        } catch {
            message = "Export fehlgeschlagen: \(error.localizedDescription)"
        }
    }
}
