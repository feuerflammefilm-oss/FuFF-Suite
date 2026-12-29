import Foundation

/// Was die Werkzeuge der Suite aus dem geöffneten Projekt bekommen. Regel 1: Die Werkzeuge erfassen
/// diese Angaben nicht selbst, sondern lesen sie von hier.
public struct ProjektDaten: Equatable {
    /// Projektordner (.fuffprojekt)
    public var ordner: URL
    public var titel: String
    /// Verknüpfter Film (nil = keiner oder nicht gefunden)
    public var film: URL?
    /// Name der aktuellen Fassung
    public var fassung: String?
    /// EDLs der aktuellen Fassung (Kopien im Projektordner)
    public var edls: [URL]
    public var bildrate: FrameRate
    /// Transkript (CSV aus FuFF Transcribe) im Projektordner
    public var transkript: URL?
    /// Änderungsdatum des Transkripts – damit Werkzeuge erkennen, dass es neu geschrieben wurde
    public var transkriptStand: Date?
    public var produktion: Produktionsdaten
    public var personen: [Person]
    public var spurbelegung: [String: SpurKategorie]
    /// Umbenannte Personen (älteste zuerst): jedes Werkzeug ersetzt die alten Namen in seiner Liste
    public var umbenennungen: [Umbenennung] = []

    /// Kennung, damit ein Werkzeug neue Umbenennungen nur einmal übernimmt
    public var umbenennungKennung: String { umbenennungen.map { "\($0.alt)>\($0.neu)" }.joined(separator: "|") }

    public init(ordner: URL, titel: String, film: URL?, fassung: String?, edls: [URL], bildrate: FrameRate,
                transkript: URL?, transkriptStand: Date?, produktion: Produktionsdaten, personen: [Person],
                spurbelegung: [String: SpurKategorie], umbenennungen: [Umbenennung] = []) {
        self.ordner = ordner; self.titel = titel; self.film = film; self.fassung = fassung; self.edls = edls
        self.bildrate = bildrate; self.transkript = transkript; self.transkriptStand = transkriptStand
        self.produktion = produktion; self.personen = personen; self.spurbelegung = spurbelegung
        self.umbenennungen = umbenennungen
    }

    /// Spuren mit einer der Kategorien, z. B. alle Musikspuren
    public func spuren(_ kategorien: Set<SpurKategorie>) -> [String] {
        spurbelegung.filter { kategorien.contains($0.value) }.map(\.key).sorted()
    }

    /// Wo ein Werkzeug seine eigenen Listendaten im Projekt sichert, z. B. Listen/Insertliste.fuffinsert
    public func listenDatei(_ name: String, endung: String) -> URL {
        let ordner = self.ordner.appendingPathComponent("Listen")
        try? FileManager.default.createDirectory(at: ordner, withIntermediateDirectories: true)
        return ordner.appendingPathComponent(name).appendingPathExtension(endung)
    }

    /// Ziel für einen Export im Projektordner: Export/Titel_Liste_ORF_Fassung_vNN.endung.
    /// Die Version zählt je Liste hoch (gezählt werden die Dateien, die schon im Export-Ordner liegen).
    public func exportZiel(liste: String, sender: String = "ORF", endung: String) -> URL {
        let export = ordner.appendingPathComponent("Export")
        try? FileManager.default.createDirectory(at: export, withIntermediateDirectories: true)
        let teile = [titel, liste, sender, fassung ?? ""].map(Projekt.dateinamenTeil).filter { !$0.isEmpty }
        let basis = teile.joined(separator: "_")
        let vorhanden = (try? FileManager.default.contentsOfDirectory(atPath: export.path)) ?? []
        var version = 1
        while vorhanden.contains(basis + String(format: "_v%02d.", version) + endung) { version += 1 }
        return export.appendingPathComponent(basis + String(format: "_v%02d.", version) + endung)
    }

    /// Kennung, an der ein Werkzeug merkt, ob es Film, EDLs oder Transkript neu laden muss
    public var filmKennung: String { film?.path ?? "" }
    public var edlKennung: String { (fassung ?? "") + "|" + edls.map(\.path).joined(separator: "|") }
    public var transkriptKennung: String {
        (transkript?.path ?? "") + "|" + (transkriptStand.map { String($0.timeIntervalSince1970) } ?? "")
    }
}

extension ProjektOrdner {
    /// Alles, was die Werkzeuge vom Projekt brauchen
    public var daten: ProjektDaten {
        let p = projekt
        let fassung = p.aktuelleFassung
        let film = p.filmPfad.flatMap { $0.isEmpty ? nil : URL(fileURLWithPath: $0) }
            .flatMap { FileManager.default.fileExists(atPath: $0.path) ? $0 : nil }
        let transkript = p.transkriptDatei.map { absolut($0) }
            .flatMap { FileManager.default.fileExists(atPath: $0.path) ? $0 : nil }
        let stand = transkript.flatMap { try? FileManager.default.attributesOfItem(atPath: $0.path)[.modificationDate] as? Date }
        var prod = p
        prod.personenInProduktionsdaten()
        let titel = p.produktion.sendetitel.isEmpty ? url.deletingPathExtension().lastPathComponent : p.produktion.sendetitel
        return ProjektDaten(
            ordner: url, titel: titel, film: film, fassung: fassung?.name,
            edls: fassung?.edlDateien.map { absolut($0) } ?? [],
            bildrate: fassung.flatMap { FrameRate.byLabel($0.bildrate) } ?? .standard,
            transkript: transkript, transkriptStand: stand, produktion: prod.produktion,
            personen: p.personen, spurbelegung: p.spurbelegung, umbenennungen: p.umbenennungen ?? [])
    }
}
