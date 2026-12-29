import FuFFCore
import AppKit
import Foundation
import SwiftUI

@MainActor
final class AppModel: ObservableObject {
    @Published var session = DialogSession() {
        didSet { recompute(); if !loading { dirty = true } }
    }
    @Published private(set) var parsed = DialogSession.Parsed()
    @Published private(set) var blocks: [Block] = []
    @Published private(set) var speakers: [SpeakerInfo] = []
    @Published private(set) var hinweise: [String] = []
    @Published var selection: Set<Block.ID> = []
    @Published var projectURL: URL?
    /// Welche Projektdateien schon übernommen sind – damit nichts doppelt geladen wird
    var angewendet: [String: String] = [:]
    @Published var dirty = false
    @Published var message: String?          // Rückmeldung (Export, Fehler)
    @Published var showSettings = false
    @Published var showSpeakers = false
    @Published var showProduktion = false
    private var loading = false
    @Published var scanProgress: Double?      // Bauchbinden lesen läuft
    private let scanCancel = CancelFlag()

    /// Für ProduktionSheet (gemeinsam mit den anderen FuFF-Tools)
    var produktion: Produktionsdaten {
        get { session.produktion }
        set { session.produktion = newValue; newValue.rememberAsLastUsed() }
    }

    var hasTranscript: Bool { session.transkript != nil }
    var openCount: Int { blocks.filter { !$0.offen.isEmpty }.count }
    /// Personen zur Auswahl: aus dem Projekt (Protagonist/innen) und aus der Insertliste
    var personenNamen: [Person] {
        var seen = Set<String>()
        return (projektPersonen + parsed.personen).filter { !$0.name.isEmpty && seen.insert($0.name.lowercased()).inserted }
    }
    /// Protagonist/innen des Projekts
    @Published var projektPersonen: [Person] = []

    init() {
        loading = true
        session.produktion = Produktionsdaten.lastUsed().nurFirma
        loading = false
    }

    var windowTitle: String {
        let name = projectURL?.deletingPathExtension().lastPathComponent
            ?? session.transkript.map { ($0.name as NSString).deletingPathExtension } ?? "FuFF Dialogliste"
        return dirty && hasTranscript ? "\(name) – bearbeitet" : name
    }

    func recompute() {
        let p = session.parsed()
        let r = DialogAnalysis.build(session.input(p))
        parsed = p
        blocks = r.blocks
        speakers = r.speakers
        hinweise = p.warnungen + r.hinweise
        let keys = Set(blocks.map(\.key))
        if !selection.isSubset(of: keys) { selection = selection.intersection(keys) }
    }

    // MARK: Dateien

    func open(_ urls: [URL]) {
        if let proj = urls.first(where: { $0.pathExtension.lowercased() == DialogSession.fileExtension }) {
            openProject(proj); return
        }
        var s = session
        var done: [String] = [], fails: [String] = []
        var filmNeu = false
        let wasEmpty = !hasTranscript && s.edls.isEmpty
        for u in urls.sorted(by: { $0.lastPathComponent < $1.lastPathComponent }) {
            do {
                switch try s.add(u) {
                case .transkript: done.append("Transkript: \(u.lastPathComponent)")
                case .uebersetzung: done.append("Übersetzung: \(u.lastPathComponent)")
                case .edl: done.append("EDL: \(u.lastPathComponent)")
                case .insertliste: done.append("Insertliste: \(u.lastPathComponent)")
                case .produktion: done.append("Produktionsdaten: \(u.lastPathComponent)")
                case .film: done.append("Film: \(u.lastPathComponent)"); filmNeu = true
                case .unbekannt: fails.append("\(u.lastPathComponent): unbekannter Dateityp")
                }
            } catch {
                fails.append(error.localizedDescription)
            }
        }
        if wasEmpty { projectURL = nil }
        session = s
        if !fails.isEmpty { message = (done + fails).joined(separator: "\n") }
        if filmNeu && hasTranscript && session.einblendungen.isEmpty { scanFilm() }
        if s.edls.count > 0 && done.contains(where: { $0.hasPrefix("EDL") }) { showSettings = true }
    }

    func openProject(_ url: URL) {
        do {
            let s = try DialogSession.load(from: url)
            loading = true
            session = s
            loading = false
            projectURL = url
            dirty = false
            selection = []
        } catch {
            loading = false
            message = "„\(url.lastPathComponent)“ konnte nicht gelesen werden: \(error.localizedDescription)"
        }
    }

    func closeAll() {
        loading = true
        var s = DialogSession()
        s.produktion = Produktionsdaten.lastUsed().nurFirma
        session = s
        loading = false
        projectURL = nil; dirty = false; selection = []
    }

    func saveProject(to url: URL) -> Bool {
        do {
            try session.save(to: url)
            projectURL = url; dirty = false
            return true
        } catch {
            message = "Sichern fehlgeschlagen: \(error.localizedDescription)"
            return false
        }
    }

    func export(to url: URL) {
        do {
            try DocxExport.write(blocks: blocks, produktion: session.produktion, laenge: parsed.laenge, to: url)
            let o = openCount
            message = "Gespeichert: \(url.lastPathComponent)" + (o > 0 ? "\n\(o) Blöcke haben noch offene Angaben (Person oder Übersetzung)." : "")
            NSWorkspace.shared.activateFileViewerSelecting([url])
        } catch {
            message = "Export fehlgeschlagen: \(error.localizedDescription)"
        }
    }

    // MARK: Bauchbinden im Film lesen (lokal)

    var hasFilm: Bool { !session.filmPfad.isEmpty }
    var bauchbindenPersonen: [String] {
        Array(Set(session.einblendungen.compactMap { DialogAnalysis.person(in: $0.text, parsed.personen)?.name })).sorted()
    }

    func scanFilm() {
        guard hasFilm, scanProgress == nil else { return }
        let url = URL(fileURLWithPath: session.filmPfad)
        guard FileManager.default.fileExists(atPath: url.path) else {
            message = "Film nicht gefunden: \(url.path)"; return
        }
        scanCancel.value = false
        scanProgress = 0
        let flag = scanCancel
        Task {
            do {
                let r = try await FilmScanner.scan(url, progress: { p in
                    Task { @MainActor in self.scanProgress = p }
                }, cancelled: { flag.value })
                session.einblendungen = r
                scanProgress = nil
                let p = bauchbindenPersonen
                message = p.isEmpty
                    ? "Film gelesen – keine Namen aus der Insertliste im Bild gefunden." + (parsed.personen.isEmpty ? " (Keine Insertliste geladen.)" : "")
                    : "Film gelesen. Bauchbinden gefunden für: \(p.joined(separator: ", "))"
            } catch is CancellationError {
                scanProgress = nil
            } catch {
                scanProgress = nil
                message = "Film konnte nicht gelesen werden: \(error.localizedDescription)"
            }
        }
    }

    func cancelScan() { scanCancel.value = true }

    // MARK: Änderungen

    func block(_ key: String) -> Block? { blocks.first { $0.key == key } }

    func change(_ key: String, _ f: (inout BlockOverride) -> Void) {
        var o = session.aenderungen[key] ?? BlockOverride()
        f(&o)
        if o.isEmpty { session.aenderungen[key] = nil } else { session.aenderungen[key] = o }
    }

    func resetBlock(_ key: String) { session.aenderungen[key] = nil }

    /// Dieselbe Änderung für mehrere Blöcke auf einmal (eine Neuberechnung).
    func changeAll(_ keys: Set<String>, _ f: (inout BlockOverride) -> Void) {
        var s = session
        for k in keys {
            var o = s.aenderungen[k] ?? BlockOverride()
            f(&o)
            s.aenderungen[k] = o.isEmpty ? nil : o
        }
        session = s
    }

    func resetAll(_ keys: Set<String>) {
        var s = session
        for k in keys { s.aenderungen[k] = nil }
        session = s
    }

    /// Gleicher Film, frisch aus Transkript, EDL und Insertliste: eigene Änderungen, Stimmen-Zuordnungen und
    /// Spurwahl verwerfen (Spur wieder automatisch vorgeschlagen). Dateien, Produktionsdaten, Filmbeginn bleiben.
    func rebuild() {
        var s = session
        s.aenderungen = [:]
        s.sprecherZuordnung = [:]
        let events = s.parsed().events
        s.sprecherSpuren = DialogAnalysis.suggestedVOTracks(events).sorted()
        session = s
        selection = []
        message = "Liste neu berechnet: \(blocks.count) Blöcke, \(openCount) mit offenen Angaben."
    }

    func setSpeaker(_ label: String, _ s: SpeakerSetting) {
        session.sprecherZuordnung[label] = (s.rolle == .auto && s.stimme.isEmpty) ? nil : s
    }
}

/// Abbruch-Schalter, der von jedem Thread gelesen werden darf.
final class CancelFlag: @unchecked Sendable {
    private let lock = NSLock()
    private var v = false
    var value: Bool {
        get { lock.lock(); defer { lock.unlock() }; return v }
        set { lock.lock(); v = newValue; lock.unlock() }
    }
}
