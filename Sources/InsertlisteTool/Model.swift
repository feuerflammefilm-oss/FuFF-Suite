import FuFFCore
import Foundation

/// Art einer Einblendung.
enum InsertArt: String, Codable, CaseIterable, Identifiable {
    case person, titel, ort, credit
    var id: String { rawValue }

    var label: String {
        switch self {
        case .person: return "Person"
        case .titel: return "Titel"
        case .ort: return "Ort"
        case .credit: return "Credit"
        }
    }
    var symbol: String {
        switch self {
        case .person: return "person.fill"
        case .titel: return "textformat"
        case .ort: return "mappin.and.ellipse"
        case .credit: return "signature"
        }
    }
    /// Beschriftung der beiden Zeilen
    var feld1: String {
        switch self {
        case .person: return "Name"
        case .titel: return "Titel"
        case .ort: return "Ort"
        case .credit: return "Credit"
        }
    }
    var neuLabel: String {
        switch self {
        case .person: return "Neue Person"
        case .titel: return "Neuer Titel"
        case .ort: return "Neuer Ort"
        case .credit: return "Neuer Credit"
        }
    }
    var feld2: String {
        switch self {
        case .person: return "Funktion"
        case .titel: return "Untertitel"
        case .ort: return "Zusatz"
        case .credit: return "Name"
        }
    }
    static func from(_ s: String) -> InsertArt? {
        switch s.trimmingCharacters(in: .whitespaces).lowercased() {
        case "person", "name", "o-ton", "interview": return .person
        case "titel", "title": return .titel
        case "ort", "verortung", "location", "insert ort": return .ort
        case "credit", "credits": return .credit
        default: return nil
        }
    }
}

/// Eine Einblendung (Bauchbinde) mit Timecode.
struct Insert: Codable, Identifiable, Hashable {
    var id = UUID()
    var art: InsertArt = .person
    /// Timecode in Frames (Band-Timecode, also inkl. Film-Start-Timecode). nil = noch nicht gesetzt.
    var tc: Int? = nil
    var zeile1 = ""          // Name / Titel / Ort
    var zeile2 = ""          // Funktion / Untertitel / Zusatz
    var bemerkung = ""       // z. B. „Schreibweise bitte prüfen“
    /// Was die Redaktion in ihrer Rückmeldung (Word) geändert hat – bis „Erledigt“ markiert
    var aenderung = ""

    init(art: InsertArt = .person, tc: Int? = nil, zeile1: String = "", zeile2: String = "", bemerkung: String = "") {
        self.art = art; self.tc = tc; self.zeile1 = zeile1; self.zeile2 = zeile2; self.bemerkung = bemerkung
    }

    enum CodingKeys: String, CodingKey { case id, art, tc, zeile1, zeile2, bemerkung, aenderung }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        art = (try? c.decodeIfPresent(InsertArt.self, forKey: .art)) ?? .person
        tc = try c.decodeIfPresent(Int.self, forKey: .tc)
        zeile1 = try c.decodeIfPresent(String.self, forKey: .zeile1) ?? ""
        zeile2 = try c.decodeIfPresent(String.self, forKey: .zeile2) ?? ""
        bemerkung = try c.decodeIfPresent(String.self, forKey: .bemerkung) ?? ""
        aenderung = try c.decodeIfPresent(String.self, forKey: .aenderung) ?? ""
    }

    var isEmpty: Bool { zeile1.trimmingCharacters(in: .whitespaces).isEmpty && zeile2.trimmingCharacters(in: .whitespaces).isEmpty }
}

/// Eine Insertliste – gesichert als .fuffinsert (JSON). Die Dialogliste liest diese Datei direkt.
struct InsertProjekt: Codable {
    var format = "FuFF Insertliste"
    var version = 1
    var gespeichert = Date()
    var bildrate = FrameRate.standard.label
    /// Timecode des ersten Filmbildes (aus der Filmdatei, der EDL oder von Hand)
    var filmStartTC = "00:00:00:00"
    var laengeSekunden: Double? = nil
    var filmPfad: String? = nil
    var edlPfad: String? = nil
    var inserts: [Insert] = []
    /// Abspann: ein Textfeld („Kamera: Name, Name“ je Zeile), ab einem Timecode
    var abspann = ""
    var abspannTC: Int? = nil
    var abspannAenderung = ""
    var produktion = Produktionsdaten()

    static let fileExtension = "fuffinsert"

    init() {}

    enum CodingKeys: String, CodingKey {
        case format, version, gespeichert, bildrate, filmStartTC, laengeSekunden, filmPfad, edlPfad, inserts, produktion,
             abspann, abspannTC, abspannAenderung
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        format = try c.decodeIfPresent(String.self, forKey: .format) ?? format
        version = try c.decodeIfPresent(Int.self, forKey: .version) ?? 1
        gespeichert = try c.decodeIfPresent(Date.self, forKey: .gespeichert) ?? Date()
        bildrate = try c.decodeIfPresent(String.self, forKey: .bildrate) ?? FrameRate.standard.label
        filmStartTC = try c.decodeIfPresent(String.self, forKey: .filmStartTC) ?? "00:00:00:00"
        laengeSekunden = try c.decodeIfPresent(Double.self, forKey: .laengeSekunden)
        filmPfad = try c.decodeIfPresent(String.self, forKey: .filmPfad)
        edlPfad = try c.decodeIfPresent(String.self, forKey: .edlPfad)
        inserts = try c.decodeIfPresent([Insert].self, forKey: .inserts) ?? []
        produktion = try c.decodeIfPresent(Produktionsdaten.self, forKey: .produktion) ?? Produktionsdaten()
        abspann = try c.decodeIfPresent(String.self, forKey: .abspann) ?? ""
        abspannTC = try c.decodeIfPresent(Int.self, forKey: .abspannTC)
        abspannAenderung = try c.decodeIfPresent(String.self, forKey: .abspannAenderung) ?? ""
    }

    var rate: FrameRate { FrameRate.byLabel(bildrate) ?? .standard }
    var startFrames: Int { Timecode.frames(filmStartTC, rate: rate, drop: false) ?? 0 }

    /// Nach Timecode sortiert; Einträge ohne Timecode bleiben in ihrer Reihenfolge am Ende.
    var sortiert: [Insert] {
        let mit = inserts.enumerated().filter { $0.element.tc != nil }
            .sorted { ($0.element.tc!, $0.offset) < ($1.element.tc!, $1.offset) }.map(\.element)
        return mit + inserts.filter { $0.tc == nil }
    }

    /// Insertliste: Timecode nur als hh:mm:ss (ohne Frames)
    func tcString(_ frames: Int?) -> String {
        guard let frames else { return "" }
        return TCFormat.hms(frames, rate: rate)
    }

    /// Eingabe von Hand: „10:04:51“, „10:04:51:12“, „100451“ … Liegt die Eingabe vor dem Film-Start-TC
    /// (z. B. „04:51“ bei Start 10:00:00), ist die Filmzeit gemeint.
    func parseTC(_ text: String) -> Int? {
        guard let f = TCFormat.parse(text, rate: rate) else { return nil }
        let start = startFrames
        return start > 0 && f < start ? start + f : f
    }

    /// Filmzeit (MM:SS ab Filmbeginn) für die Anzeige neben dem Band-Timecode
    func filmzeit(_ frames: Int?) -> String {
        guard let frames else { return "" }
        let s = max(0, Int((Double(frames - startFrames) / rate.fps).rounded(.down)))
        return String(format: "%02d:%02d", s / 60, s % 60)
    }

    func save(to url: URL) throws {
        var s = self
        s.gespeichert = Date()
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        enc.dateEncodingStrategy = .iso8601
        try enc.encode(s).write(to: url, options: .atomic)
    }

    static func load(from url: URL) throws -> InsertProjekt {
        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .iso8601
        return try dec.decode(InsertProjekt.self, from: Data(contentsOf: url))
    }
}

enum TCFormat {
    static func string(_ frames: Int, rate: FrameRate) -> String {
        let fps = rate.nominal
        let f = max(0, frames)
        let s = f / fps
        return String(format: "%02d:%02d:%02d:%02d", s / 3600, (s / 60) % 60, s % 60, f % fps)
    }

    /// Frames → „hh:mm:ss“ (Frames abgeschnitten)
    static func hms(_ frames: Int, rate: FrameRate) -> String {
        let s = max(0, frames) / rate.nominal
        return String(format: "%02d:%02d:%02d", s / 3600, (s / 60) % 60, s % 60)
    }

    /// Eingabe tolerant lesen: „10:00:12:05“, „10:00:12“ (Frames 0), „12:05“ = MM:SS,
    /// nur Ziffern wie am Schnittplatz: „100512“ = 10:05:12, „512“ = 00:05:12
    static func parse(_ text: String, rate: FrameRate) -> Int? {
        var t = text.trimmingCharacters(in: .whitespaces)
        if !t.isEmpty, t.count <= 6, t.allSatisfy({ $0.isASCII && $0.isNumber }) {
            let d = String(repeating: "0", count: 6 - t.count) + t
            let a = Array(d)
            t = "\(String(a[0...1])):\(String(a[2...3])):\(String(a[4...5]))"
        }
        let parts = t
            .split(whereSeparator: { ":;.,".contains($0) }).map { Int($0) }
        guard parts.allSatisfy({ $0 != nil }) else { return nil }
        let n = parts.map { $0! }
        switch n.count {
        case 4: return Timecode.frames(t, rate: rate, drop: false)
        case 3: return Timecode.frames("\(n[0]):\(n[1]):\(n[2]):0", rate: rate, drop: false)
        case 2: return Timecode.frames("0:\(n[0]):\(n[1]):0", rate: rate, drop: false)
        default: return nil
        }
    }
}

/// Personen aus einem FuFF-Transcribe-Transkript (CSV): jede benannte Stimme beim ersten Auftreten.
/// „Name, Funktion“ in Transcribe wird in Name und Funktion geteilt. Off-Stimme und „Sprecher 1“ … zählen nicht.
enum TranskriptPersonen {
    static func isGeneric(_ s: String) -> Bool {
        s.isEmpty || s.range(of: #"^(sprecher|speaker|person|spk)\s*\d+$"#, options: [.regularExpression, .caseInsensitive]) != nil
    }
    static func isNoName(_ s: String) -> Bool {
        s.range(of: #"^(ohne\s*(insert|name|bauchbinde)|kein(e)?\s*(insert|name|bauchbinde)|unbekannt|n\.?\s?n\.?)$"#,
                options: [.regularExpression, .caseInsensitive]) != nil
    }
    static func isOff(_ s: String) -> Bool {
        s.range(of: #"^(off[ -]?stimme|sprecher|sprecherin|sprecher/in|sprecher:in|sprecher\*in|off|off-text|offtext|off-sprecher(in)?|erzähler(in)?|kommentar|narrator|narration|voice ?over|vo)$"#,
                options: [.regularExpression, .caseInsensitive]) != nil
    }

    /// (Sekunden ab Filmbeginn, Name, Funktion)
    static func personen(_ utterances: [Utterance]) -> [(zeit: Double, name: String, funktion: String)] {
        var seen = Set<String>()
        var out: [(Double, String, String)] = []
        for u in utterances.sorted(by: { $0.start < $1.start }) {
            let label = u.speaker.trimmingCharacters(in: .whitespaces)
            if isGeneric(label) || isNoName(label) || isOff(label) { continue }
            guard seen.insert(label.lowercased()).inserted else { continue }
            var name = label, funktion = ""
            if let r = label.range(of: ",") {
                name = String(label[..<r.lowerBound]).trimmingCharacters(in: .whitespaces)
                funktion = String(label[r.upperBound...]).trimmingCharacters(in: .whitespaces)
                // „Kurt Remele, Kurt Remele, Theologe“ → Name nicht doppelt in der Funktion
                while !name.isEmpty, funktion.lowercased().hasPrefix(name.lowercased()) {
                    funktion = String(funktion.dropFirst(name.count))
                        .trimmingCharacters(in: CharacterSet(charactersIn: " ,;–-"))
                }
            }
            out.append((u.start, name, funktion))
        }
        return out
    }
}
