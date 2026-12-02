import FuFFCore
import Foundation

/// Alles, was eine Dialogliste ausmacht – Eingabedateien (als Text eingebettet), Einstellungen, Änderungen.
/// Wird als .fuffdialog gesichert (JSON) und funktioniert auch, wenn die Originaldateien verschoben wurden.
struct DialogSession: Codable {
    struct Quelle: Codable, Hashable {
        var name: String
        var pfad: String = ""
        var inhalt: String
    }
    struct InsertDatei: Codable, Hashable {
        var name: String
        var zeilen: [String]
    }

    var format = "FuFF Dialogliste"
    var version = 1
    var gespeichert = Date()
    var transkript: Quelle?
    var uebersetzung: Quelle?
    var edls: [Quelle] = []
    var insertliste: InsertDatei?
    var bildrate = FrameRate.standard.label
    var filmStartTC = ""                       // leer = automatisch aus der EDL
    var sprecherSpuren: [String] = []
    var sprecherZuordnung: [String: SpeakerSetting] = [:]
    var aenderungen: [String: BlockOverride] = [:]
    var produktion = Produktionsdaten()
    var filmPfad = ""                          // nur der Pfad – der Film selbst wird nicht eingebettet
    var einblendungen: [Einblendung] = []      // im Filmbild gelesene Texte (Bauchbinden)

    static let fileExtension = "fuffdialog"

    init() {}

    enum CodingKeys: String, CodingKey {
        case format, version, gespeichert, transkript, uebersetzung, edls, insertliste, bildrate, filmStartTC,
             sprecherSpuren, sprecherZuordnung, aenderungen, produktion, filmPfad, einblendungen
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        format = try c.decodeIfPresent(String.self, forKey: .format) ?? format
        version = try c.decodeIfPresent(Int.self, forKey: .version) ?? 1
        gespeichert = try c.decodeIfPresent(Date.self, forKey: .gespeichert) ?? Date()
        transkript = try c.decodeIfPresent(Quelle.self, forKey: .transkript)
        uebersetzung = try c.decodeIfPresent(Quelle.self, forKey: .uebersetzung)
        edls = try c.decodeIfPresent([Quelle].self, forKey: .edls) ?? []
        insertliste = try c.decodeIfPresent(InsertDatei.self, forKey: .insertliste)
        bildrate = try c.decodeIfPresent(String.self, forKey: .bildrate) ?? FrameRate.standard.label
        filmStartTC = try c.decodeIfPresent(String.self, forKey: .filmStartTC) ?? ""
        sprecherSpuren = try c.decodeIfPresent([String].self, forKey: .sprecherSpuren) ?? []
        sprecherZuordnung = try c.decodeIfPresent([String: SpeakerSetting].self, forKey: .sprecherZuordnung) ?? [:]
        aenderungen = try c.decodeIfPresent([String: BlockOverride].self, forKey: .aenderungen) ?? [:]
        produktion = try c.decodeIfPresent(Produktionsdaten.self, forKey: .produktion) ?? Produktionsdaten()
        filmPfad = try c.decodeIfPresent(String.self, forKey: .filmPfad) ?? ""
        einblendungen = try c.decodeIfPresent([Einblendung].self, forKey: .einblendungen) ?? []
    }

    func save(to url: URL) throws {
        var s = self
        s.gespeichert = Date()
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        enc.dateEncodingStrategy = .iso8601
        try enc.encode(s).write(to: url, options: .atomic)
    }

    static func load(from url: URL) throws -> DialogSession {
        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .iso8601
        return try dec.decode(DialogSession.self, from: Data(contentsOf: url))
    }

    // MARK: Abgeleitete Daten

    var rate: FrameRate { FrameRate.byLabel(bildrate) ?? .standard }

    struct Parsed {
        var utterances: [Utterance] = []
        var translation: [Utterance] = []
        var events: [EDLEvent] = []
        var personen: [Person] = []
        var filmStartFrames = 0
        var laenge: Double? = nil
        var audioTracks: [String] = []
        var trackExamples: [String: [String]] = [:]
        var warnungen: [String] = []
    }

    /// Automatischer Filmbeginn: erster Record-In; liegt er knapp nach einer vollen Stunde, die volle Stunde.
    static func autoStart(_ events: [EDLEvent], rate: FrameRate) -> Int {
        guard let first = events.map(\.recordIn).min() else { return 0 }
        let hour = 3600 * rate.nominal
        let full = (first / hour) * hour
        return first - full <= 120 * rate.nominal ? full : first
    }

    static func tcString(_ frames: Int, rate: FrameRate) -> String {
        let fps = rate.nominal
        let f = frames % fps, s = frames / fps
        return String(format: "%02d:%02d:%02d:%02d", s / 3600, (s / 60) % 60, s % 60, f)
    }

    func parsed() -> Parsed {
        var p = Parsed()
        if let t = transkript {
            do { p.utterances = try TranscriptCSV.parse(text: t.inhalt, name: t.name) }
            catch { p.warnungen.append(error.localizedDescription) }
        }
        if let t = uebersetzung {
            do { p.translation = try TranscriptCSV.parse(text: t.inhalt, name: t.name) }
            catch { p.warnungen.append(error.localizedDescription) }
        }
        for (n, e) in edls.enumerated() {
            let prefix = edls.count > 1 ? "\((e.name as NSString).deletingPathExtension) · " : ""
            let f = EDLParser.parse(text: e.inhalt, url: URL(fileURLWithPath: e.name), rate: rate, trackPrefix: prefix)
            p.warnungen += f.warnings.map { "\(e.name): \($0)" }
            p.events += f.events
            _ = n
        }
        if let f = Timecode.frames(filmStartTC, rate: rate, drop: false) { p.filmStartFrames = f }
        else { p.filmStartFrames = Self.autoStart(p.events, rate: rate) }
        if let i = insertliste {
            let r = Insertliste.parse(lines: i.zeilen, filmStart: Double(p.filmStartFrames) / rate.fps)
            p.personen = r.personen
            p.warnungen += r.warnungen
        }
        if let last = p.events.map(\.recordOut).max() {
            p.laenge = Double(last - p.filmStartFrames) / rate.fps
        } else if let l = p.utterances.map(\.end).max() {
            p.laenge = l
        }
        var ex: [String: [String]] = [:]
        for e in p.events where !e.track.hasSuffix("V") {
            var l = ex[e.track, default: []]
            if l.count < 3 && !l.contains(e.clipName) && !e.clipName.isEmpty { l.append(e.clipName) }
            ex[e.track] = l
        }
        p.trackExamples = ex
        p.audioTracks = Set(p.events.filter { !$0.track.hasSuffix("V") }.map(\.track)).sorted {
            $0.localizedStandardCompare($1) == .orderedAscending }
        return p
    }

    func input(_ p: Parsed) -> DialogInput {
        DialogInput(utterances: p.utterances, translation: p.translation, events: p.events, rate: rate,
                    filmStartFrames: p.filmStartFrames, sprecherSpuren: Set(sprecherSpuren), personen: p.personen,
                    speakerSettings: sprecherZuordnung, overrides: aenderungen, einblendungen: einblendungen)
    }

    // MARK: Dateien hinzufügen (Rolle wird aus der Endung bzw. dem Inhalt erkannt)

    enum Hinzu { case transkript, uebersetzung, edl, insertliste, produktion, film, unbekannt }

    @discardableResult
    mutating func add(_ url: URL) throws -> Hinzu {
        let ext = url.pathExtension.lowercased()
        switch ext {
        case "csv", "tsv":
            let text = try EDLParser.readText(url)
            let new = try TranscriptCSV.parse(text: text, name: url.lastPathComponent)
            let q = Quelle(name: url.lastPathComponent, pfad: url.path, inhalt: text)
            if let t = transkript, let old = try? TranscriptCSV.parse(text: t.inhalt, name: t.name),
               TranscriptCSV.sameTiming(old, new) {
                uebersetzung = q          // gleiche Zeiten = Übersetzung aus FuFF Transcribe
                return .uebersetzung
            }
            transkript = q
            return .transkript
        case "edl", "txt":
            let text = try EDLParser.readText(url)
            edls.removeAll { $0.name == url.lastPathComponent }
            edls.append(Quelle(name: url.lastPathComponent, pfad: url.path, inhalt: text))
            if edls.count == 1 { bildrate = EDLParser.suggestedRate(url).label }
            if sprecherSpuren.isEmpty {
                let f = EDLParser.parse(text: text, url: url, rate: rate)
                sprecherSpuren = DialogAnalysis.suggestedVOTracks(f.events).sorted()
            }
            return .edl
        case "docx":
            insertliste = InsertDatei(name: url.lastPathComponent, zeilen: try DocxReader.lines(url))
            let sug = Insertliste.suggestions(Insertliste.parse(lines: insertliste!.zeilen, filmStart: 0))
            if produktion.sprecher.isEmpty, let v = sug["sprecher"] { produktion.sprecher = v }
            if produktion.regie.isEmpty, let v = sug["regie"] { produktion.regie = v }
            if produktion.autor.isEmpty, let v = sug["autor"] { produktion.autor = v }
            return .insertliste
        case Produktionsdaten.fileExtension:
            produktion = try Produktionsdaten.load(from: url)
            return .produktion
        case _ where FilmScanner.filmEndungen.contains(ext):
            if filmPfad != url.path { einblendungen = [] }
            filmPfad = url.path
            return .film
        default:
            return .unbekannt
        }
    }
}
