import AppKit
import Foundation
import SwiftUI
import UniformTypeIdentifiers

@MainActor
final class ProjectStore: ObservableObject {
    @Published var project = Project() {
        didSet { dirty = true; scheduleAutosave() }
    }
    @Published var fileURL: URL?
    /// Welche Projektdateien schon übernommen sind – damit nichts doppelt geladen wird
    var angewendet: [String: String] = [:]
    /// Namen der Personen im Projekt – für die Vorschläge beim Tippen der Beschreibung
    var projektPersonen: [String] = []
    /// Protagonist/innen des Projekts – Vorschläge nach „OT “
    var projektProtagonisten: [String] = []
    /// Schnitte (Record-In/Out der Bildspuren) aus der EDL der aktuellen Fassung im Projekt –
    /// zum Springen, auch wenn die EDL nicht in Zeilen übernommen wurde
    @Published var projektSchnitte: [Int] = []
    /// EDLs der aktuellen Fassung im Projekt (für „Zeilen aus der EDL bilden“)
    var projektEDLs: [URL] = []
    /// Spur → Bildspur der Schnittliste (1 Eigendreh, 2 ORF-Archiv, 3 Stock) laut Spurbelegung des Projekts
    var projektSpuren: [URL: Int] = [:]
    /// Exporte landen im Projektordner unter Export/, Dateiname mit Titel, Fassung und Version
    var exportZiel: (() -> URL)?
    /// Bitte an die Ansicht, das Beschreibungsfeld zu fokussieren (zählt hoch)
    @Published var fokusAnfrage = 0
    /// Bitte an die Ansicht, das Beschreibungsfeld zu verlassen (zählt hoch)
    @Published var fokusEnde = 0
    @Published var dirty = false
    @Published var selection = Set<UUID>()
    /// Zeile, die gerade im Eingabefeld unter dem Film beschrieben wird
    @Published var activeRowID: UUID?
    @Published var transcripts = TranscriptLibrary.load()
    @Published var error: String?
    @Published var showSettings = false
    /// EDL-Dateien, die gerade importiert werden (Fenster zur Spur-Zuordnung)
    @Published var pendingImport: [PendingEDL] = []
    /// Auswahl wurde vom Programm gesetzt (dann nicht zum Zeilenanfang springen)
    var programmaticSelection = false

    let player = FilmPlayer()
    private var autosaveTask: Task<Void, Never>?

    struct PendingEDL: Identifiable {
        let id = UUID()
        var url: URL
        var edl: EDL
        /// 0 = Spuren wie in der EDL
        var track: Int
    }

    static let fileExtension = "schnittliste"
    static let videoExtensions: Set<String> = ["mp4", "mov", "m4v", "qt"]

    /// Letzte Liste vom vorigen Mal (wird beim Start nicht automatisch geöffnet)
    @Published var lastSession: String?

    init() {
        // Sicherung vom letzten Mal beiseitelegen, damit eine neue Liste sie nicht überschreibt
        let fm = FileManager.default
        if let auto = Self.autosaveURL, let prev = Self.previousURL, fm.fileExists(atPath: auto.path) {
            try? fm.removeItem(at: prev)
            try? fm.moveItem(at: auto, to: prev)
        }
        if let prev = Self.previousURL,
           let p = try? JSONDecoder().decode(Project.self, from: Data(contentsOf: prev)), !p.rows.isEmpty || p.filmPath != nil {
            let title = p.header.titel.isEmpty
                ? (UserDefaults.standard.string(forKey: "autosaveFile").map { URL(fileURLWithPath: $0).deletingPathExtension().lastPathComponent } ?? "ohne Titel")
                : p.header.titel
            lastSession = "\(title) – \(p.rows.count) Zeilen"
        }
        dirty = false
    }

    /// Letzte Liste wieder öffnen (aus der Sicherung, auch ungesicherte Änderungen).
    func restoreLastSession() {
        guard let prev = Self.previousURL,
              let p = try? JSONDecoder().decode(Project.self, from: Data(contentsOf: prev)) else { return }
        project = p
        if let path = UserDefaults.standard.string(forKey: "autosaveFile"), FileManager.default.fileExists(atPath: path) {
            fileURL = URL(fileURLWithPath: path)
        }
        lastSession = nil
        reloadFilm()
        dirty = true
    }

    var windowTitle: String {
        let name = fileURL?.deletingPathExtension().lastPathComponent ?? "Neue Schnittliste"
        return dirty ? "\(name) – bearbeitet" : name
    }

    var selectedRows: [Row] { project.rows.filter { selection.contains($0.id) } }

    /// Aktuelle Position im Film als Sendungs-Timecode (Frames)
    var playheadFrame: Int {
        project.filmStart + Int((player.seconds * Double(project.fps)).rounded())
    }

    func seek(frame: Int) {
        player.seek(seconds: Double(frame - project.filmStart) / Double(project.fps))
    }

    // MARK: - Zeilen bearbeiten

    func update(_ id: UUID, _ change: (inout Row) -> Void) {
        guard let i = project.rows.firstIndex(where: { $0.id == id }) else { return }
        change(&project.rows[i])
    }

    func row(_ id: UUID?) -> Row? { project.rows.first { $0.id == id } }

    func binding(_ id: UUID, _ key: WritableKeyPath<Row, String?>, fallback: @escaping () -> String) -> Binding<String> {
        Binding(
            get: { [weak self] in self?.project.rows.first { $0.id == id }?[keyPath: key] ?? fallback() },
            set: { [weak self] v in self?.update(id) { $0[keyPath: key] = v } }
        )
    }

    private func select(_ ids: Set<UUID>) {
        programmaticSelection = true
        selection = ids
    }

    func mergeSelection() {
        let keep = project.rows.first { selection.contains($0.id) }?.id
        project.merge(selection)
        if let keep { select([keep]) }
    }

    func splitSelection() {
        let before = Set(project.rows.map(\.id))
        project.split(selection)
        select(Set(project.rows.map(\.id)).subtracting(before).union(selection.intersection(Set(project.rows.map(\.id)))))
    }

    func splitBySource(all: Bool) {
        project.splitBySource(all ? nil : selection)
    }

    func removeSelection() {
        project.remove(selection)
        select([])
    }

    /// Beschreibung, Quelle und Herkunft einer Zeile als Regel für alle Clips mit diesem Namen speichern.
    func applyToClip(_ row: Row) {
        guard let shot = project.shots(of: row).first else { return }
        let name = shot.name
        var rule = project.rules.first { $0.pattern.caseInsensitiveCompare(name) == .orderedSame }
            ?? ClipRule(pattern: name)
        rule.motiv = project.motiv(row, transcripts: transcripts)
        rule.herkunft = project.herkunft(row)
        rule.categoryID = project.category(of: row).id
        if let i = project.rules.firstIndex(where: { $0.id == rule.id }) {
            project.rules[i] = rule
        } else {
            project.rules.insert(rule, at: 0)   // genaue Clip-Regeln vor allgemeine Muster
        }
        for i in project.rows.indices where project.shots(of: project.rows[i]).first?.name == name {
            project.rows[i].motiv = nil
            project.rows[i].herkunft = nil
            project.rows[i].categoryID = nil
        }
        project.regroup()
    }

    func rebuild() {
        project.rebuild()
        select([])
    }

    // MARK: - Mitschreiben beim Abspielen

    /// Schnitt an der aktuellen Position: die laufende Zeile endet hier, eine neue beginnt.
    func cutHere() {
        project.startLoggingIfEmpty()
        // genau an der Filmstelle – nur ein EDL-Schnitt höchstens 2 Bilder daneben zieht den Schnitt an
        let hier = playheadFrame
        let frame = schnittFrames.min(by: { abs($0 - hier) < abs($1 - hier) }).flatMap { abs($0 - hier) <= 2 ? $0 : nil } ?? hier
        guard let id = project.cut(at: frame) else { NSSound.beep(); return }
        activeRowID = id
        select([id])
    }

    /// Zeile, die beim Abspielen gerade zu sehen ist
    func followPlayhead() {
        let id = project.row(at: playheadFrame)?.id
        if id != activeRowID { activeRowID = id }
    }

    /// Letzten Schnitt (Anfang der aktiven Zeile) verschieben.
    func nudgeCut(frames: Int) {
        guard let r = row(activeRowID) else { return }
        project.setStart(r.id, to: r.start + frames)
        if let n = row(activeRowID) { seek(frame: n.start) }
    }

    /// "OT Name" in die Beschreibung der aktiven Zeile einsetzen.
    func insertOT() {
        guard let r = row(activeRowID) ?? project.row(at: playheadFrame) else { return }
        var text = "OT"
        if let name = transcripts.speaker(at: playheadFrame, project: project)?.speaker {
            let before = project.rows.filter { $0.start < r.start }.compactMap(\.motiv)
            let seen = before.contains { $0.localizedCaseInsensitiveContains("OT \(name)") }
            if !(project.otNameFirstOnly && seen) { text += " \(name)" }
        } else {
            text += " "
        }
        let current = r.motiv ?? ""
        let sep = current.trimmingCharacters(in: .whitespaces).isEmpty ? "" : (current.hasSuffix(" ") ? "" : " / ")
        update(r.id) { $0.motiv = current + sep + text }
        activeRowID = r.id
    }

    /// Quelle der aktiven bzw. ausgewählten Zeilen setzen (0 = erste Spur …)
    func setQuelle(_ index: Int) {
        guard index < project.categories.count else { return }
        let id = project.categories[index].id
        let ids = activeRowID.map { [$0] } ?? Array(selection)
        for r in ids { update(r) { $0.categoryID = id } }
    }

    /// Angaben der vorigen Zeile übernehmen.
    func copyPrevious() {
        guard let id = activeRowID ?? selection.first,
              let i = project.rows.firstIndex(where: { $0.id == id }), i > 0 else { return }
        let prev = project.rows[i - 1]
        let motiv = project.motiv(prev, transcripts: transcripts)
        update(id) {
            $0.motiv = motiv
            $0.herkunft = prev.herkunft
            $0.categoryID = prev.categoryID
            $0.rechte = prev.rechte
        }
    }

    /// Vorschläge für das Wort, das gerade getippt wird (Glossar, Sprecher, frühere Beschreibungen).
    func suggestions(for text: String) -> [String] {
        let words = text.split(separator: " ", omittingEmptySubsequences: false).map(String.init)
        let word = words.last ?? ""
        let trimmed = word.trimmingCharacters(in: CharacterSet(charactersIn: ",/&;()"))
        // Nach „OT “: Protagonist/innen des Projekts (und wer im Transkript einen Namen hat), auch schon ohne Buchstaben
        let nachOT = words.count >= 2 && words[words.count - 2].uppercased() == "OT"
        if nachOT || word.uppercased() == "OT" {
            var pool = projektProtagonisten
            pool += transcripts.transcripts.flatMap { t in (t.speakerNames ?? [:]).values }
                .map { ($0.components(separatedBy: ",").first ?? $0).trimmingCharacters(in: .whitespaces) }
            var seen = Set<String>()
            let t = nachOT ? trimmed.lowercased() : ""
            return pool.filter { !$0.isEmpty && (t.isEmpty || $0.lowercased().hasPrefix(t) && $0.count > t.count) }
                .filter { seen.insert($0.lowercased()).inserted }
                .prefix(6).map { $0 }
        }
        guard trimmed.count >= 2 else { return [] }
        var pool = project.glossary + projektPersonen
        pool += transcripts.transcripts.flatMap { t in (t.speakerNames ?? [:]).values }
        pool += project.rows.compactMap(\.motiv)
        var seen = Set<String>()
        return pool
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty && $0.count > trimmed.count && $0.lowercased().hasPrefix(trimmed.lowercased()) }
            .filter { seen.insert($0.lowercased()).inserted }
            .prefix(6)
            .map { $0 }
    }

    /// Ersetzt das angefangene Wort durch den Vorschlag.
    func complete(_ text: String, with suggestion: String) -> String {
        // „OT“ ohne Leerzeichen: Name dahinter setzen statt „OT“ zu ersetzen
        let last = text.split(separator: " ", omittingEmptySubsequences: false).last.map(String.init) ?? ""
        if last.uppercased() == "OT" { return text + " " + suggestion + " " }
        guard let r = text.range(of: " ", options: .backwards) else { return suggestion + " " }
        return String(text[..<r.upperBound]) + suggestion + " "
    }

    // MARK: - Produktionsdaten

    static let productionExtension = "fuffprod"

    func chooseProduction() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [UTType(filenameExtension: Self.productionExtension) ?? .json, .json]
        panel.prompt = "Übernehmen"
        panel.message = "Produktionsdaten aus der AKM-Liste (.fuffprod) übernehmen."
        guard panel.runModal() == .OK, let url = panel.url else { return }
        importProduction(url)
    }

    func importProduction(_ url: URL) {
        do {
            let notes = try project.header.importProduction(Data(contentsOf: url))
            if !notes.isEmpty { error = notes.joined(separator: "\n") }
        } catch {
            self.error = "Die Produktionsdaten konnten nicht gelesen werden: \(error.localizedDescription)"
        }
    }

    // MARK: - Tasten

    /// Wie der Film mit der Tastatur bewegt wird
    enum TastenModus: String, CaseIterable, Identifiable {
        /// ←/→ ±1 s, ↑/↓ ±5 s
        case analog
        /// J K L wie am Schnittplatz, ←/→ ±1 Bild, ↑/↓ von Schnitt zu Schnitt
        case jkl
        var id: String { rawValue }
        var label: String { self == .analog ? "±1 s / ±5 s" : "J K L" }
    }

    @Published var tastenModus: TastenModus =
        TastenModus(rawValue: UserDefaults.standard.string(forKey: "schnittliste.tasten") ?? "") ?? .analog {
        didSet { UserDefaults.standard.set(tastenModus.rawValue, forKey: "schnittliste.tasten") }
    }

    /// Alle Schnitte der EDL (Sendungs-Timecode in Frames), die im Film liegen
    var schnittFrames: [Int] {
        let p = project
        var cuts = Set(p.shots.flatMap { [$0.recordIn, $0.recordOut] })
        if cuts.isEmpty { cuts = Set(projektSchnitte) }          // EDL im Projekt, aber nicht in Zeilen übernommen
        if cuts.isEmpty { cuts = Set(p.rows.map(\.start)) }      // ohne EDL: Zeilenanfänge
        let ende = p.filmDuration > 0 ? p.filmStart + p.filmDuration : Int.max
        return cuts.filter { $0 >= p.filmStart && $0 < ende }.sorted()
    }

    /// Zum vorigen / nächsten Schnitt springen – der Film hält an und zeigt das erste Bild des neuen Schnitts.
    func springeZuSchnitt(vorwaerts: Bool) {
        guard project.filmPath != nil else { return }
        let jetzt = playheadFrame
        let cuts = schnittFrames
        guard let ziel = vorwaerts ? cuts.first(where: { $0 > jetzt }) : cuts.last(where: { $0 < jetzt }) else {
            NSSound.beep(); return
        }
        player.pause()
        player.seek(frame: ziel - project.filmStart, fps: project.fps)
    }

    /// Beginn der Sequenz aus den EDL-Schnitten: erster Record-In, auf die volle Stunde abgerundet,
    /// wenn er höchstens 2 Minuten danach liegt (z. B. 01:00:00:00) – sonst der erste Record-In selbst.
    static func sequenzStart(_ schnitte: [Int], fps: Int) -> Int? {
        guard let erster = schnitte.min(), fps > 0 else { return nil }
        let stunde = 3600 * fps
        let voll = (erster / stunde) * stunde
        return erster - voll <= 120 * fps ? voll : erster
    }

    /// Enter beim Mitschreiben: Zeile hier beenden – und gibt es EDL-Schnitte, zuerst zum nächsten Schnitt springen.
    /// So geht es Schnitt für Schnitt: beschreiben, Enter, beschreiben, Enter …
    /// Enter (nicht beim Tippen): Schnitt genau hier – und gleich die Beschreibung der neuen Zeile tippen.
    func schneidenUndBeschreiben() {
        cutHere()
        fokusAnfrage += 1
    }

    /// Enter nach dem Tippen der Beschreibung: fertig – Film springt zum nächsten EDL-Schnitt.
    /// Dort schneidet das nächste Enter. Ohne EDL bleibt der Film, wo er ist.
    func beschreibungFertig() {
        fokusEnde += 1
        if project.filmPath != nil, schnittFrames.contains(where: { $0 > playheadFrame }) {
            springeZuSchnitt(vorwaerts: true)
        }
    }

    /// Zeilen aus der EDL der aktuellen Fassung bilden (Bildspuren laut Spurbelegung vorbelegt; bestätigen im Dialog)
    func zeilenAusProjektEDL() {
        var liste: [PendingEDL] = []
        for u in projektEDLs {
            guard let edl = try? EDL.load(u, fps: project.fps) else { continue }
            liste.append(PendingEDL(url: u, edl: edl, track: projektSpuren[u] ?? 0))
        }
        if liste.isEmpty { error = "Im Projekt ist noch keine EDL. Unter „Projekt“ eine Fassung hinzufügen." } else { pendingImport = liste }
    }

    private var keyMonitor: Any?
    /// In der FuFF Tools: false, solange ein anderes Werkzeug vorne ist.
    var isActive = true

    /// Tasten ohne ⌘/⌥ im Film. Analog: ←/→ = 1 s, ↑ = 5 s vor, ↓ = 5 s zurück. JKL: J K L, ←/→ = 1 Bild,
    /// ↑ = nächster, ↓ = voriger Schnitt. Immer: A/S = voriger/nächster Schnitt.
    /// Beim Tippen in einer einzeiligen Beschreibung gelten ↑/↓ trotzdem für den Film (dort haben sie sonst
    /// keine Aufgabe); ←/→ bewegen beim Tippen den Cursor – Esc beendet das Tippen.
    func installArrowKeys() {
        guard keyMonitor == nil else { return }
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, self.isActive else { return event }
            let mods = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
                .subtracting([.numericPad, .function])
            guard mods.isEmpty, self.project.filmPath != nil,
                  let window = event.window, window.isKeyWindow, window.attachedSheet == nil else { return event }
            if let text = window.firstResponder as? NSTextView {
                // Esc beendet das Tippen, danach gehören alle Tasten wieder dem Film
                if event.keyCode == 53 { window.makeFirstResponder(nil); return nil }
                // Einzeiliges Feld: ↑/↓ gehen immer an den Film, ←/→ nur solange das Feld leer ist
                // (sonst bewegen sie den Cursor im Text)
                guard text.isFieldEditor else { return event }
                let pfeilHoch = event.keyCode == 126 || event.keyCode == 125
                let pfeilSeite = (event.keyCode == 123 || event.keyCode == 124) && text.string.isEmpty
                guard pfeilHoch || pfeilSeite else { return event }
            } else if event.keyCode == 36 || event.keyCode == 76 {
                // Enter ohne Textfeld: Schnitt hier (bzw. zum nächsten EDL-Schnitt) und gleich weiterschreiben
                self.schneidenUndBeschreiben()
                return nil
            }
            let bild = self.playheadFrame - self.project.filmStart
            switch (self.tastenModus, event.keyCode) {
            case (.analog, 123): self.player.step(seconds: -1)   // ←
            case (.analog, 124): self.player.step(seconds: 1)    // →
            case (.analog, 126): self.player.step(seconds: 5)    // ↑ 5 s vor
            case (.analog, 125): self.player.step(seconds: -5)   // ↓ 5 s zurück
            case (.jkl, 123): self.player.pause(); self.player.seek(frame: max(0, bild - 1), fps: self.project.fps)   // ← 1 Bild
            case (.jkl, 124): self.player.pause(); self.player.seek(frame: bild + 1, fps: self.project.fps)          // → 1 Bild
            case (.jkl, 126): self.springeZuSchnitt(vorwaerts: true)                  // ↑ nächster Schnitt
            case (.jkl, 125): self.springeZuSchnitt(vorwaerts: false)                 // ↓ voriger Schnitt
            default:
                switch (self.tastenModus, event.charactersIgnoringModifiers?.lowercased()) {
                case (_, "a"): self.springeZuSchnitt(vorwaerts: false)
                case (_, "s"): self.springeZuSchnitt(vorwaerts: true)
                case (.jkl, "j"): self.player.shuttle(vorwaerts: false)
                case (.jkl, "k"): self.player.pause()
                case (.jkl, "l"): self.player.shuttle(vorwaerts: true)
                default: return event
                }
            }
            return nil
        }
    }

    // MARK: - Film

    func chooseFilm() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.movie, .mpeg4Movie, .quickTimeMovie]
        panel.prompt = "Laden"
        panel.message = "Fertigen Film zum Mitschauen wählen (H.264, HEVC oder ProRes als MP4/MOV)."
        guard panel.runModal() == .OK, let url = panel.url else { return }
        loadFilm(url)
    }

    func loadFilm(_ url: URL, keepStart: Bool = false) {
        Task {
            do {
                let info = try await player.load(url, fps: project.fps)
                if project.sources.isEmpty, let r = info.fps, [24, 25, 30, 50, 60].contains(r) { project.fps = r }
                project.filmPath = url.path
                project.filmDuration = Int((info.durationSeconds * Double(project.fps)).rounded())
                if !keepStart {
                    if let tc = info.startFrames {
                        project.filmStart = tc
                    } else if !project.sources.isEmpty {
                        project.filmStart = project.recordStart   // Film beginnt mit der Sequenz
                    } else if let start = Self.sequenzStart(projektSchnitte, fps: project.fps) {
                        project.filmStart = start                 // EDL im Projekt, aber (noch) nicht in Zeilen
                    } else {
                        project.filmStart = 0
                    }
                    // Ohne übernommene EDL beginnt die Sendung mit dem Film (Liste zählt ab 00:00:00)
                    if project.sources.isEmpty { project.recordStart = project.filmStart }
                }
                project.startLoggingIfEmpty()
                reloadTranscripts()
                followPlayhead()
            } catch {
                self.error = "Der Film konnte nicht geladen werden: \(error.localizedDescription)"
            }
        }
    }

    private func reloadFilm() {
        guard let path = project.filmPath, FileManager.default.fileExists(atPath: path) else { return }
        loadFilm(URL(fileURLWithPath: path), keepStart: true)
    }

    func closeFilm() {
        player.unload()
        project.filmPath = nil
        project.filmDuration = 0
    }

    // MARK: - Datei

    func newProject() {
        guard confirmDiscard() else { return }
        player.unload()
        project = Project()
        fileURL = nil
        select([])
        activeRowID = nil
        dirty = false
    }

    func open() {
        guard confirmDiscard() else { return }
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [UTType(filenameExtension: Self.fileExtension) ?? .json, .json]
        panel.prompt = "Öffnen"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        open(url)
    }

    func open(_ url: URL) {
        do {
            project = try JSONDecoder().decode(Project.self, from: Data(contentsOf: url))
            fileURL = url
            UserDefaults.standard.set(url.path, forKey: "lastFile")
            select([])
            activeRowID = nil
            player.unload()
            reloadFilm()
            dirty = false
        } catch {
            self.error = "Die Schnittliste konnte nicht geöffnet werden: \(error.localizedDescription)"
        }
    }

    @discardableResult
    func save(as: Bool = false) -> Bool {
        var url = fileURL
        if url == nil || `as` {
            let panel = NSSavePanel()
            panel.allowedContentTypes = [UTType(filenameExtension: Self.fileExtension) ?? .json]
            panel.nameFieldStringValue = suggestedName + "." + Self.fileExtension
            guard panel.runModal() == .OK, let u = panel.url else { return false }
            url = u
        }
        guard let url else { return false }
        do {
            try encoded().write(to: url, options: .atomic)
            fileURL = url
            UserDefaults.standard.set(url.path, forKey: "lastFile")
            dirty = false
            return true
        } catch {
            self.error = "Speichern fehlgeschlagen: \(error.localizedDescription)"
            return false
        }
    }

    private func encoded() throws -> Data {
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try enc.encode(project)
    }

    /// Sicherheitskopie nach jeder Änderung (nach kurzer Pause), damit nach einem Absturz nichts fehlt.
    private static var autosaveURL: URL? {
        guard let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else { return nil }
        let dir = base.appendingPathComponent("FuFF Schnittliste", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("Sicherung.schnittliste")
    }

    private static var previousURL: URL? {
        autosaveURL?.deletingLastPathComponent().appendingPathComponent("Vorige Sitzung.schnittliste")
    }

    private func scheduleAutosave() {
        autosaveTask?.cancel()
        autosaveTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled, let self, let url = Self.autosaveURL, let data = try? self.encoded() else { return }
            try? data.write(to: url, options: .atomic)
            // merken, zu welcher Datei die Sicherung gehört
            UserDefaults.standard.set(self.fileURL?.path, forKey: "autosaveFile")
        }
    }

    private var suggestedName: String {
        let t = project.header.titel.trimmingCharacters(in: .whitespaces)
        return t.isEmpty ? "Schnittliste" : "Schnittliste_\(t)"
    }

    private func confirmDiscard() -> Bool {
        guard dirty, !project.rows.isEmpty else { return true }
        let alert = NSAlert()
        alert.messageText = "Änderungen sichern?"
        alert.informativeText = "Die aktuelle Schnittliste wurde noch nicht gesichert."
        alert.addButton(withTitle: "Sichern")
        alert.addButton(withTitle: "Abbrechen")
        alert.addButton(withTitle: "Nicht sichern")
        switch alert.runModal() {
        case .alertFirstButtonReturn: return save()
        case .alertThirdButtonReturn: return true
        default: return false
        }
    }

    // MARK: - EDL

    func chooseEDLs() {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = true
        panel.allowedContentTypes = [UTType(filenameExtension: "edl") ?? .plainText, .plainText]
        panel.prompt = "Laden"
        panel.message = "Eine EDL mit allen Spuren – oder je Videospur eine eigene EDL."
        guard panel.runModal() == .OK else { return }
        loadEDLs(panel.urls)
    }

    func loadEDLs(_ urls: [URL]) {
        var list: [PendingEDL] = []
        for (i, url) in urls.enumerated() {
            do {
                let edl = try EDL.load(url, fps: project.fps)
                // mehrere Dateien: der Reihe nach V1, V2, V3 vorschlagen
                list.append(PendingEDL(url: url, edl: edl, track: urls.count > 1 ? min(i + 1, 3) : 0))
            } catch {
                self.error = "\(url.lastPathComponent): \(error.localizedDescription)"
            }
        }
        if !list.isEmpty { pendingImport = list }
    }

    /// `keepRows`: bisherige (mitgeschriebene) Zeilen behalten und die EDL nur für Schnitte und Quellen nutzen.
    func finishImport(keepRows: Bool) {
        let fps = project.fps
        let sources = pendingImport.map {
            EDLSource(name: $0.url.lastPathComponent, edl: (try? EDL.load($0.url, fps: fps)) ?? $0.edl,
                      track: $0.track == 0 ? nil : $0.track)
        }
        pendingImport = []
        if keepRows {
            project.sources = sources
            project.rebuild()
        } else {
            project.importEDLs(sources)
        }
        if project.header.titel.isEmpty, let t = sources.first?.edl.title, !t.isEmpty {
            project.header.titel = t
        }
        if project.filmPath != nil, project.filmStart == 0 { project.filmStart = project.recordStart }
        select([])
    }

    // MARK: - Export

    func exportExcel() {
        guard !project.rows.isEmpty else {
            error = "Die Schnittliste hat noch keine Zeilen. Film abspielen und mit Enter Schnitte setzen – oder „Zeilen aus der EDL bilden“."
            return
        }
        let url: URL
        if let ziel = exportZiel?() {
            url = ziel      // im Projekt: Export/Titel_Schnittliste_ORF_Fassung_vNN.xlsx
        } else {
            let panel = NSSavePanel()
            panel.allowedContentTypes = [UTType(filenameExtension: "xlsx") ?? .data]
            panel.nameFieldStringValue = suggestedName + ".xlsx"
            guard panel.runModal() == .OK, let u = panel.url else { return }
            url = u
        }
        do {
            try XLSXExport.data(project: project, transcripts: transcripts).write(to: url, options: .atomic)
            NSWorkspace.shared.activateFileViewerSelecting([url])
        } catch {
            self.error = "Export fehlgeschlagen: \(error.localizedDescription)"
        }
    }

    /// Transkript-Ordner des Projekts (nil = ohne Projekt)
    var transkriptOrdner: URL?
    func reloadTranscripts() { transcripts = TranscriptLibrary.load(projekt: transkriptOrdner) }
}
