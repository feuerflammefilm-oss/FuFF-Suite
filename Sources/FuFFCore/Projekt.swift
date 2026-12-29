import Foundation

// MARK: - FuFF-Projekt (siehe KONZEPT.md, Abschnitte 1–8)
//
// Ein Projekt ist ein Film oder eine Folge. Es liegt als Ordner auf der Platte:
//
//     <Titel>.fuffprojekt/
//         projekt.json      alle Angaben (Projektdaten, Personen, Fassungen, Spurbelegung, Export-Verlauf)
//         EDL/              Kopien der EDLs, je Fassung
//         Transkript/       Kopie des Transkripts (CSV aus FuFF Transcribe)
//         Export/           exportierte Listen
//
// Der Film wird nur verknüpft (Pfad), nicht kopiert.
// Grundregel: Jede Information wird genau einmal erfasst; die Listen lesen sie von hier.

/// Listen bzw. Stellen, auf denen eine Person erscheinen kann.
public enum Liste: String, Codable, CaseIterable, Identifiable {
    case insert, abspann, dialogliste, akm, schnittliste, stabliste

    public var id: String { rawValue }

    public var titel: String {
        switch self {
        case .insert: return "Insert"
        case .abspann: return "Abspann"
        case .dialogliste: return "Dialogliste"
        case .akm: return "AKM-Liste"
        case .schnittliste: return "Schnittliste"
        case .stabliste: return "Stabliste"
        }
    }
}

/// Vor der Kamera oder hinter der Kamera.
public enum PersonenRolle: String, Codable, CaseIterable {
    case protagonist, team

    public var titel: String { self == .protagonist ? "Protagonist/in" : "Team" }
}

/// Eine Person im Projekt – einmal erfasst, auf allen angehakten Listen gültig.
public struct Person: Codable, Equatable, Identifiable {
    public var id: UUID
    public var name: String
    public var rolle: PersonenRolle
    public var funktion: String
    public var listen: Set<Liste>
    public var notiz: String

    /// Neue Person; die Häkchen werden aus Rolle und Funktion vorbelegt.
    public init(id: UUID = UUID(), name: String, rolle: PersonenRolle, funktion: String,
                listen: Set<Liste>? = nil, notiz: String = "") {
        self.id = id
        self.name = name
        self.rolle = rolle
        self.funktion = funktion
        self.listen = listen ?? Person.vorbelegung(rolle: rolle, funktion: funktion)
        self.notiz = notiz
    }

    /// Häufige Funktionen zur Auswahl (frei ergänzbar)
    public static let funktionsvorschlaege = [
        "Regie", "Buch", "Autor/Gestaltung", "Kamera", "Ton", "Schnitt", "Produzent", "Produktionsleitung",
        "Redaktion", "Sprecher/in", "Regieassistenz", "Musik", "Grafik", "Farbkorrektur", "Tonmischung", "Recherche",
    ]

    /// Welche Listen eine Funktion üblicherweise braucht. Von Hand änderbar.
    public static func vorbelegung(rolle: PersonenRolle, funktion: String) -> Set<Liste> {
        if rolle == .protagonist { return [.insert, .dialogliste] }
        let f = funktion.lowercased()
        var l: Set<Liste> = [.abspann, .stabliste]
        if f.contains("regie") && !f.contains("assist") { l.formUnion([.akm, .schnittliste]) }
        if f.contains("produzent") || f.contains("produktion") { l.formUnion([.akm, .schnittliste]) }
        if f.contains("redaktion") || f.contains("redakteur") { l.insert(.schnittliste) }
        if f.contains("sprecher") { l.insert(.dialogliste) }
        return l
    }
}

/// Eine Schnittfassung (Rohschnitt, Abnahme, Sendefassung …) mit ihrer EDL.
/// Eine klassische EDL kennt nur eine Bildspur; bei mehreren Bildspuren gibt es mehrere EDL-Dateien je Fassung.
public struct Fassung: Codable, Equatable, Identifiable {
    public var id: UUID
    public var name: String
    /// Pfade relativ zum Projektordner, z. B. "EDL/Abnahme/film.edl"
    public var edlDateien: [String]
    /// Bildrate als Bezeichnung aus `FrameRate.all`, z. B. "25"
    public var bildrate: String
    public var angelegt: Date

    public init(id: UUID = UUID(), name: String, edlDateien: [String], bildrate: String, angelegt: Date = Projekt.jetzt()) {
        self.id = id
        self.name = name
        self.edlDateien = edlDateien
        self.bildrate = bildrate
        self.angelegt = angelegt
    }
}

/// Was auf einer Spur liegt. Wird beim EDL-Import von Hand gewählt.
public enum SpurKategorie: String, Codable, CaseIterable, Identifiable {
    case eigendreh, orfArchiv, stock, inserts
    case interview, atmo, sprecherScratch, sprecherFinal, musik
    case sonstiges, ignorieren

    public var id: String { rawValue }

    public var titel: String {
        switch self {
        case .eigendreh: return "Eigendreh"
        case .orfArchiv: return "ORF-Archiv"
        case .stock: return "Stock"
        case .inserts: return "Inserts"
        case .interview: return "Interview"
        case .atmo: return "Atmo"
        case .sprecherScratch: return "Sprecher (Scratch)"
        case .sprecherFinal: return "Sprecher (final)"
        case .musik: return "Musik"
        case .sonstiges: return "Sonstiges"
        case .ignorieren: return "ignorieren"
        }
    }

    public var istBild: Bool { [.eigendreh, .orfArchiv, .stock, .inserts].contains(self) }

    /// Vorschlag aus Spur und Clipnamen – nur ein Vorschlag, die Entscheidung trifft man im Import-Dialog.
    public static func vorschlag(spur: String, beispiele: [String]) -> SpurKategorie? {
        let namen = beispiele.joined(separator: " ").uppercased()
        func hat(_ w: [String]) -> Bool { w.contains { namen.contains($0) } }
        let ton = (spur.components(separatedBy: " · ").last ?? spur).hasPrefix("A")
        if ton {
            if hat(["SPRECH", "VOICE", "VO_", "VO ", "OFF", "SCRATCH"]) { return .sprecherScratch }
            if hat(["MUSIK", "MUSIC", "MUS0", "MUS_", "APM", "SCORE"]) { return .musik }
            if hat(["ATMO", "AMBI", "SFX", "GERÄUSCH"]) { return .atmo }
            if hat(["INTERVIEW", "IV_", "IV "]) { return .interview }
            return nil
        }
        if hat(["BB ", "BAUCHBINDE", "INSERT", "GRAFIK", "TITEL"]) { return .inserts }
        if hat(["ORF", "ARCHIV"]) { return .orfArchiv }
        if hat(["STOCK", "GETTY", "SHUTTERSTOCK", "POND5", "STORYBLOCKS"]) { return .stock }
        return nil
    }
}

/// Eine belegte Spur einer EDL (für den Import-Dialog)
public struct SpurInfo: Identifiable, Equatable {
    public var spur: String
    public var clips: Int
    public var beispiele: [String]
    public var id: String { spur }
}

/// Ein Eintrag im Export-Verlauf.
public struct ExportEintrag: Codable, Equatable {
    public var liste: String          // z. B. "Schnittliste"
    public var sender: String         // z. B. "ORF"
    public var fassungID: UUID?
    public var version: Int
    public var datei: String          // relativ zum Projektordner
    public var datum: Date

    public init(liste: String, sender: String, fassungID: UUID?, version: Int, datei: String, datum: Date = Projekt.jetzt()) {
        self.liste = liste
        self.sender = sender
        self.fassungID = fassungID
        self.version = version
        self.datei = datei
        self.datum = datum
    }
}

/// Alle Angaben eines Projekts (Inhalt von projekt.json).
public struct Projekt: Codable, Equatable {
    public static let formatVersion = 1

    public var format: Int = Projekt.formatVersion
    public var produktion: Produktionsdaten
    public var personen: [Person] = []
    /// Verknüpfter Film (absoluter Pfad); wird nicht kopiert.
    public var filmPfad: String?
    /// Transkript-Kopie relativ zum Projektordner
    public var transkriptDatei: String?
    public var fassungen: [Fassung] = []
    public var aktuelleFassungID: UUID?
    /// Spur (z. B. "V", "A1", "Bild2 · V") → Kategorie
    public var spurbelegung: [String: SpurKategorie] = [:]
    public var exporte: [ExportEintrag] = []
    /// Umbenannte Personen (älteste zuerst) – die Werkzeuge übernehmen sie in ihre Listen
    public var umbenennungen: [Umbenennung]?

    public init(produktion: Produktionsdaten = Produktionsdaten()) {
        self.produktion = produktion
    }

    public var aktuelleFassung: Fassung? {
        fassungen.first { $0.id == aktuelleFassungID } ?? fassungen.last
    }

    /// Regel 1: Namen werden nur in der Personenliste erfasst. Die Kopffelder der Sender-Formulare
    /// (Regie, Produzent, Autor …) werden daraus gefüllt, damit bestehende Listen und .fuffprod weiter stimmen.
    public mutating func personenInProduktionsdaten() {
        let team = personen.filter { $0.rolle == .team && !$0.name.isEmpty }
        let namen = { (passt: (String) -> Bool) -> String in
            team.filter { passt($0.funktion.lowercased()) }.map(\.name).joined(separator: ", ")
        }
        produktion.regie = namen { $0.contains("regie") && !$0.contains("assist") }
        produktion.regieassistenz = namen { $0.contains("regieassist") }
        produktion.produzent = namen { $0.contains("produzent") }
        produktion.autor = namen { $0.contains("autor") || $0.contains("gestalt") || $0 == "buch" }
        produktion.sprecher = namen { $0.contains("sprecher") }
        produktion.redaktion = namen { $0.contains("redaktion") || $0.contains("redakteur") }
    }

    /// Personen, die auf einer bestimmten Liste erscheinen
    public func personenAuf(_ liste: Liste) -> [Person] {
        personen.filter { $0.listen.contains(liste) }
    }

    /// Alle Spuren einer Kategorie, z. B. alle Musikspuren für die AKM-Liste
    public func spuren(_ kategorie: SpurKategorie) -> [String] {
        spurbelegung.filter { $0.value == kategorie }.map(\.key).sorted()
    }

    /// Nächste Versionsnummer für eine Liste (je Liste und Sender fortlaufend)
    public func naechsteVersion(liste: String, sender: String) -> Int {
        (exporte.filter { $0.liste == liste && $0.sender == sender }.map(\.version).max() ?? 0) + 1
    }

    /// Dateiname nach dem Muster Titel_Liste_Sender_Fassung_v03.ext
    public func exportDateiname(liste: String, sender: String, fassung: Fassung?, version: Int, endung: String) -> String {
        let titel = produktion.sendetitel.isEmpty ? "Projekt" : produktion.sendetitel
        let teile = [titel, liste, sender, fassung?.name ?? ""]
            .map(Projekt.dateinamenTeil)
            .filter { !$0.isEmpty }
        return teile.joined(separator: "_") + String(format: "_v%02d.", version) + endung
    }

    /// Nur Buchstaben, Ziffern und Bindestrich; Leerzeichen werden zu Bindestrichen.
    static func dateinamenTeil(_ s: String) -> String {
        var out = ""
        for ch in s.trimmingCharacters(in: .whitespaces) {
            if ch.isLetter || ch.isNumber { out.append(ch) }
            else if ch == " " || ch == "-" || ch == "_" { if !out.hasSuffix("-") { out.append("-") } }
        }
        return out.trimmingCharacters(in: CharacterSet(charactersIn: "-"))
    }

    /// Aktuelle Zeit auf ganze Sekunden (damit Speichern und Laden exakt gleich bleiben)
    public static func jetzt() -> Date {
        Date(timeIntervalSince1970: Date().timeIntervalSince1970.rounded(.down))
    }
}

// MARK: - Projektordner

public enum ProjektFehler: LocalizedError {
    case keinProjekt(URL)
    case neueresFormat(Int)
    case existiert(URL)

    public var errorDescription: String? {
        switch self {
        case .keinProjekt(let u): return "„\(u.lastPathComponent)“ ist kein FuFF-Projekt (projekt.json fehlt)."
        case .neueresFormat(let v): return "Das Projekt stammt aus einer neueren Version von FuFF Tools (Format \(v)). Bitte FuFF Tools aktualisieren."
        case .existiert(let u): return "„\(u.lastPathComponent)“ gibt es schon."
        }
    }
}

/// Ein geöffnetes Projekt: Ordner + Inhalt.
public struct ProjektOrdner {
    public static let endung = "fuffprojekt"
    public static let datei = "projekt.json"

    public let url: URL
    public var projekt: Projekt

    /// Neues Projekt anlegen. Firmenangaben aus `vorlage` werden übernommen, alles Filmbezogene ist leer.
    public static func anlegen(in elternordner: URL, titel: String, vorlage: Produktionsdaten? = nil) throws -> ProjektOrdner {
        let name = Projekt.dateinamenTeil(titel).isEmpty ? "Projekt" : Projekt.dateinamenTeil(titel)
        let url = elternordner.appendingPathComponent(name).appendingPathExtension(endung)
        if FileManager.default.fileExists(atPath: url.path) { throw ProjektFehler.existiert(url) }
        let fm = FileManager.default
        for unter in ["EDL", "Transkript", "Export"] {
            try fm.createDirectory(at: url.appendingPathComponent(unter), withIntermediateDirectories: true)
        }
        var p = Projekt(produktion: (vorlage ?? Produktionsdaten()).nurFirma)
        p.produktion.sendetitel = titel
        let ordner = ProjektOrdner(url: url, projekt: p)
        try ordner.speichern()
        return ordner
    }

    public static func oeffnen(_ url: URL) throws -> ProjektOrdner {
        let json = url.appendingPathComponent(datei)
        guard FileManager.default.fileExists(atPath: json.path) else { throw ProjektFehler.keinProjekt(url) }
        let p = try decoder.decode(Projekt.self, from: Data(contentsOf: json))
        if p.format > Projekt.formatVersion { throw ProjektFehler.neueresFormat(p.format) }
        return ProjektOrdner(url: url, projekt: p)
    }

    public func speichern() throws {
        try ProjektOrdner.encoder.encode(projekt).write(to: url.appendingPathComponent(ProjektOrdner.datei), options: .atomic)
    }

    // MARK: Dateien

    /// Neue Fassung: die EDLs werden in EDL/<Fassung>/ kopiert. Die neue Fassung wird zur aktuellen.
    @discardableResult
    public mutating func fassungHinzufuegen(name: String, edls: [URL], bildrate: FrameRate) throws -> Fassung {
        var teil = Projekt.dateinamenTeil(name)
        if teil.isEmpty { teil = "Fassung" }
        let ziel = url.appendingPathComponent("EDL").appendingPathComponent(teil)
        try FileManager.default.createDirectory(at: ziel, withIntermediateDirectories: true)
        var relativ: [String] = []
        for edl in edls {
            let kopie = ziel.appendingPathComponent(edl.lastPathComponent)
            try ProjektOrdner.kopieren(edl, nach: kopie)
            relativ.append("EDL/\(teil)/\(edl.lastPathComponent)")
        }
        let f = Fassung(name: name, edlDateien: relativ, bildrate: bildrate.label)
        projekt.fassungen.append(f)
        projekt.aktuelleFassungID = f.id
        return f
    }

    /// Transkript (CSV aus FuFF Transcribe) in den Projektordner kopieren; ersetzt ein vorhandenes.
    public mutating func transkriptSetzen(_ quelle: URL) throws {
        let kopie = url.appendingPathComponent("Transkript").appendingPathComponent(quelle.lastPathComponent)
        try ProjektOrdner.kopieren(quelle, nach: kopie)
        projekt.transkriptDatei = "Transkript/\(quelle.lastPathComponent)"
    }

    /// Transkript aus der Transkription der Suite direkt ins Projekt schreiben (CSV aus FuFF Transcribe).
    /// Ersetzt ein vorhandenes; bei jeder Änderung im Transkript wird neu geschrieben.
    public mutating func transkriptSchreiben(_ daten: Data, dateiname: String) throws {
        var name = Projekt.dateinamenTeil((dateiname as NSString).deletingPathExtension)
        if name.isEmpty { name = "Transkript" }
        let ordner = url.appendingPathComponent("Transkript")
        try FileManager.default.createDirectory(at: ordner, withIntermediateDirectories: true)
        try daten.write(to: ordner.appendingPathComponent(name + ".csv"), options: .atomic)
        projekt.transkriptDatei = "Transkript/\(name).csv"
    }

    public func absolut(_ relativ: String) -> URL { url.appendingPathComponent(relativ) }

    /// Film verknüpft und erreichbar? (nil = kein Film verknüpft)
    public var filmGefunden: Bool? {
        guard let p = projekt.filmPfad, !p.isEmpty else { return nil }
        return FileManager.default.fileExists(atPath: p)
    }

    /// Alle EDLs einer Fassung gelesen. Bei mehreren EDLs bekommen die Spuren den Dateinamen vorangestellt.
    public func edls(_ fassung: Fassung) throws -> [EDLFile] {
        let rate = FrameRate.byLabel(fassung.bildrate) ?? .standard
        let mehrere = fassung.edlDateien.count > 1
        return try fassung.edlDateien.map { rel in
            let u = absolut(rel)
            let prefix = mehrere ? u.deletingPathExtension().lastPathComponent + " · " : ""
            return try EDLParser.parse(u, rate: rate, trackPrefix: prefix)
        }
    }

    /// Für den Import-Dialog: belegte Spuren mit Anzahl der Clips und ein paar Beispiel-Clipnamen.
    public func belegteSpuren(_ fassung: Fassung) throws -> [SpurInfo] {
        var zaehler: [String: Int] = [:]
        var beispiele: [String: [String]] = [:]
        for file in try edls(fassung) {
            for e in file.events {
                zaehler[e.track, default: 0] += 1
                let name = e.clipName.isEmpty ? e.reel : e.clipName
                if beispiele[e.track, default: []].count < 3, !beispiele[e.track, default: []].contains(name) {
                    beispiele[e.track, default: []].append(name)
                }
            }
        }
        return zaehler.keys.sorted(by: ProjektOrdner.spurVorher).map { spur in
            SpurInfo(spur: spur, clips: zaehler[spur] ?? 0, beispiele: beispiele[spur] ?? [])
        }
    }

    /// Die Spurbelegung gilt fürs ganze Projekt und wird so von Fassung zu Fassung übernommen.
    /// Liefert die Spuren einer Fassung, die noch keine Kategorie haben (neu dazugekommen).
    public func offeneSpuren(_ fassung: Fassung) throws -> [String] {
        try belegteSpuren(fassung).map(\.spur).filter { projekt.spurbelegung[$0] == nil }
    }

    // MARK: Export-Verlauf

    /// Zielpfad für den nächsten Export einer Liste (Dateiname mit fortlaufender Version)
    public func naechsterExport(liste: String, sender: String, endung: String) -> (url: URL, version: Int) {
        let v = projekt.naechsteVersion(liste: liste, sender: sender)
        let name = projekt.exportDateiname(liste: liste, sender: sender, fassung: projekt.aktuelleFassung, version: v, endung: endung)
        return (url.appendingPathComponent("Export").appendingPathComponent(name), v)
    }

    /// Nach erfolgreichem Export im Verlauf festhalten
    public mutating func exportVermerken(liste: String, sender: String, version: Int, datei: URL) {
        let rel = datei.path.hasPrefix(url.path + "/") ? String(datei.path.dropFirst(url.path.count + 1)) : datei.path
        projekt.exporte.append(ExportEintrag(liste: liste, sender: sender, fassungID: projekt.aktuelleFassung?.id,
                                             version: version, datei: rel))
    }

    // MARK: Hilfen

    static func kopieren(_ quelle: URL, nach ziel: URL) throws {
        let fm = FileManager.default
        if quelle.standardizedFileURL == ziel.standardizedFileURL { return }
        if fm.fileExists(atPath: ziel.path) { try fm.removeItem(at: ziel) }
        try fm.copyItem(at: quelle, to: ziel)
    }

    /// Bildspuren vor Tonspuren, Tonspuren numerisch (A2 vor A10)
    static func spurVorher(_ a: String, _ b: String) -> Bool {
        func schluessel(_ s: String) -> (String, Int, Int, String) {
            let teile = s.components(separatedBy: " · ")
            let datei = teile.count > 1 ? teile[0] : ""
            let spur = teile.last ?? s
            let ton = spur.hasPrefix("A") ? 1 : 0
            return (datei, ton, Int(spur.dropFirst()) ?? 0, spur)
        }
        return schluessel(a) < schluessel(b)
    }

    static let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.outputFormatting = [.prettyPrinted, .sortedKeys]
        e.dateEncodingStrategy = .iso8601
        return e
    }()

    static let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }()
}

// MARK: - Umbenennen von Personen

/// Eine Person hat einen neuen Namen bekommen (z. B. Tippfehler in der Transkription korrigiert).
/// Das Projekt merkt sich die Umbenennungen; jedes Werkzeug übernimmt sie in seine Liste.
public struct Umbenennung: Codable, Equatable, Hashable {
    public var alt: String
    public var neu: String

    public init(alt: String, neu: String) {
        self.alt = alt.trimmingCharacters(in: .whitespaces)
        self.neu = neu.trimmingCharacters(in: .whitespaces)
    }

    /// Nur der Name aus „Name, Funktion“
    public static func nameTeil(_ s: String) -> String {
        (s.components(separatedBy: ",").first ?? s).trimmingCharacters(in: .whitespaces)
    }

    /// Ein Namensfeld („Name“ oder „Name, Funktion“): neuer Wert, wenn es diese Person ist, sonst nil.
    public func name(_ s: String) -> String? {
        let t = s.trimmingCharacters(in: .whitespaces)
        guard !alt.isEmpty, !neu.isEmpty, alt != neu else { return nil }
        if t.compare(alt, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame { return neu }
        if t.lowercased().hasPrefix(alt.lowercased() + ",") { return neu + t.dropFirst(alt.count) }
        return nil
    }

    /// Freier Text (z. B. „OT Elisbeth Gruber“): den Namen als ganzes Wort ersetzen. nil = kommt nicht vor.
    public func text(_ s: String) -> String? {
        guard !alt.isEmpty, !neu.isEmpty, alt != neu else { return nil }
        let muster = "(?<![\\p{L}\\p{N}])" + NSRegularExpression.escapedPattern(for: alt) + "(?![\\p{L}\\p{N}])"
        guard let re = try? NSRegularExpression(pattern: muster, options: [.caseInsensitive]) else { return nil }
        let r = NSRange(s.startIndex..., in: s)
        guard re.firstMatch(in: s, range: r) != nil else { return nil }
        return re.stringByReplacingMatches(in: s, range: r, withTemplate: NSRegularExpression.escapedTemplate(for: neu))
    }

    /// Alle Umbenennungen der Reihe nach auf ein Namensfeld anwenden
    public static func name(_ s: String, _ liste: [Umbenennung]) -> String {
        liste.reduce(s) { $1.name($0) ?? $0 }
    }

    /// Alle Umbenennungen der Reihe nach auf freien Text anwenden
    public static func text(_ s: String, _ liste: [Umbenennung]) -> String {
        liste.reduce(s) { $1.text($0) ?? $0 }
    }
}
