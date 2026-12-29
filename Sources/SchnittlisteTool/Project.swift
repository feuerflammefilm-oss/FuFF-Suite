import Foundation

// MARK: - Kopfdaten (wie ORF-Ausschnitt-Erfassung)

struct Header: Codable, Hashable, Sendable {
    var titel = ""
    var prodNummer = ""
    var materialNummer = ""
    /// "Eigenproduktion", "Auftragsproduktion" oder "Koproduktion"
    var produktionsart = "Auftragsproduktion"
    var produzent = ""
    /// S-Verantwortlicher / Redakteur
    var redakteur = ""
    var fuerRichtigkeit = ""
    var autor = ""
    var regie = ""
    var abteilung = ""
    var datum = Date()
    var sendedatum: Date?
    /// Gesamtlänge von Hand (Sekunden); nil = automatisch
    var gesamtlaenge: Int?

    static let produktionsarten = ["Eigenproduktion", "Auftragsproduktion", "Koproduktion"]

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        func s(_ k: CodingKeys) -> String { (try? c.decodeIfPresent(String.self, forKey: k)) ?? nil ?? "" }
        titel = s(.titel)
        prodNummer = s(.prodNummer)
        materialNummer = s(.materialNummer)
        produktionsart = s(.produktionsart)
        produzent = s(.produzent)
        redakteur = s(.redakteur)
        fuerRichtigkeit = s(.fuerRichtigkeit)
        autor = s(.autor)
        regie = s(.regie)
        abteilung = s(.abteilung)
        datum = (try? c.decodeIfPresent(Date.self, forKey: .datum)) ?? nil ?? Date()
        sendedatum = (try? c.decodeIfPresent(Date.self, forKey: .sendedatum)) ?? nil
        gesamtlaenge = (try? c.decodeIfPresent(Int.self, forKey: .gesamtlaenge)) ?? nil
    }

    /// Produktionsdaten aus der AKM-Liste (.fuffprod) übernehmen. Liefert Hinweise zu Feldern, die nicht passten.
    mutating func importProduction(_ data: Data) throws -> [String] {
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw CocoaError(.fileReadCorruptFile)
        }
        func v(_ key: String) -> String {
            (json[key] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        }
        var notes: [String] = []
        let haupt = v("sendetitel"), unter = v("untertitel")
        if !haupt.isEmpty { titel = unter.isEmpty ? haupt : "\(haupt) – \(unter)" }
        func take(_ key: String, _ target: inout String) { let x = v(key); if !x.isEmpty { target = x } }
        take("produktionsnummer", &prodNummer)
        take("materialnummer", &materialNummer)
        take("produktionsart", &produktionsart)
        take("produzent", &produzent)
        take("fuerRichtigkeit", &fuerRichtigkeit)
        // Regie = Autor / Gestalter; "firma" ist die ORF-Abteilung (z. B. FP8)
        take("regie", &autor)
        take("autor", &autor)
        take("firma", &abteilung)
        take("abteilung", &abteilung)
        let sv = v("sendungsverantwortlich")
        redakteur = !sv.isEmpty ? sv : (v("redaktion").isEmpty ? redakteur : v("redaktion"))
        let sd = v("sendedatum1")
        if !sd.isEmpty {
            if let d = Self.parseDate(sd) { sendedatum = d } else { notes.append("Sendedatum „\(sd)“ ist kein gültiges Datum – bitte von Hand eintragen.") }
        }
        return notes
    }

    /// "08.12.2026" → Datum (nur vierstellige Jahre)
    static func parseDate(_ s: String) -> Date? {
        let parts = s.split(separator: ".").map { Int($0) }
        guard parts.count == 3, let d = parts[0], let m = parts[1], let y = parts[2],
              (1...31).contains(d), (1...12).contains(m), (1900...2200).contains(y) else { return nil }
        return Calendar.current.date(from: DateComponents(year: y, month: m, day: d))
    }
}

// MARK: - Quelle (je Videospur)

/// Quelle, die einer Videospur zugeordnet ist (V1 = Eigendreh, V2 = ORF-Archiv, V3 = Fremdmaterial),
/// mit Vorbelegung für Herkunft (Produktionsfirma, ORF-Archiv, Artlist …) und Rechteumfang.
struct Category: Codable, Hashable, Identifiable, Sendable {
    var id = UUID()
    var track: Int
    var name: String
    var herkunft: String
    var rechte: String

    static let defaults: [Category] = [
        Category(track: 1, name: "Eigendreh", herkunft: "Feuer und Flamme Film", rechte: "alle Rechte abgegolten"),
        Category(track: 2, name: "ORF-Archiv", herkunft: "ORF-Archiv", rechte: "nur für diese Produktion"),
        Category(track: 3, name: "Fremdmaterial", herkunft: "", rechte: "nur für diese Produktion"),
    ]
}

/// Regel für Clips, deren Name zu einem Muster passt (z. B. "NATURHIS_*" → ORF-Archiv).
struct ClipRule: Codable, Hashable, Identifiable, Sendable {
    var id = UUID()
    /// Muster mit * als Platzhalter, ohne Beachtung der Groß-/Kleinschreibung
    var pattern: String
    /// Clips komplett weglassen (z. B. Titel-Grafiken)
    var ignore = false
    var categoryID: UUID?
    var motiv = ""
    var herkunft = ""

    func matches(_ name: String) -> Bool {
        let p = pattern.trimmingCharacters(in: .whitespaces)
        guard !p.isEmpty else { return false }
        // * = beliebig viele Zeichen. Jedes andere Zeichen passt auch auf "?",
        // weil EDLs Umlaute oft verlieren ("KÖBERL" → "K?BERL").
        var regex = "^"
        for ch in p {
            if ch == "*" {
                regex += ".*"
            } else {
                regex += "(?:" + NSRegularExpression.escapedPattern(for: String(ch)) + "|\\?)"
            }
        }
        regex += "$"
        return name.range(of: regex, options: [.regularExpression, .caseInsensitive]) != nil
    }

    static let defaults: [ClipRule] = [
        ClipRule(pattern: "*.PSD", ignore: true),
        ClipRule(pattern: "TITEL*", ignore: true),
    ]
}

// MARK: - Bildspur

/// Ein sichtbares Stück der fertigen Sendung (oberste Videospur gewinnt).
struct Shot: Codable, Hashable, Sendable {
    var name: String
    var reel: String
    var track: Int
    var recordIn: Int
    var recordOut: Int
    var sourceIn: Int
}

/// Ton-Ereignis (für die Verknüpfung mit Transkripten).
struct AudioClip: Codable, Hashable, Sendable {
    var name: String
    var recordIn: Int
    var recordOut: Int
    var sourceIn: Int
}

/// Eine Zeile der Schnittliste. Zeiten in Frames, absoluter Timecode der Sendung (z. B. ab 01:00:00:00).
struct Row: Codable, Hashable, Identifiable, Sendable {
    var id = UUID()
    var start: Int
    var end: Int
    var motiv: String?
    var categoryID: UUID?
    /// Produktionsfirma, ORF-Archiv, Artlist …
    var herkunft: String?
    var rechte: String?
    /// Grenzen von Hand gesetzt (Schnitt, Zusammenfassen, Teilen) – bleibt beim Neu-Aufbauen erhalten
    var manual = false

    var hasOverrides: Bool {
        manual || motiv != nil || categoryID != nil || herkunft != nil || rechte != nil
    }
}

/// Eine eingelesene EDL. `track` = alle Bild-Ereignisse auf diese Videospur legen (nil = wie in der EDL).
struct EDLSource: Codable, Sendable {
    var name: String
    var edl: EDL
    var track: Int?
}

// MARK: - Projekt

struct Project: Codable, Sendable {
    var header = Header()
    var fps = 25
    /// Timecode, bei dem die Sendung beginnt (z. B. 01:00:00:00) – wird in der Liste zu 00:00:00
    var recordStart = 0
    var categories = Category.defaults
    var rules = ClipRule.defaults
    var sources: [EDLSource] = []
    var shots: [Shot] = []
    var audio: [AudioClip] = []
    var rows: [Row] = []
    /// Ende des letzten Bildes (auch weggelassener Grafiken wie Schlusstafel)
    var programEnd = 0
    /// Automatisch zusammenfassen: pro Clip oder alles Aufeinanderfolgende gleicher Quelle
    var groupMode = GroupMode.clip
    /// Kürzere Stücke werden an die vorige Zeile gehängt (Sekunden)
    var minSeconds = 1

    // Film zum Mitschauen
    var filmPath: String?
    /// Timecode des ersten Bildes im Film (Frames)
    var filmStart = 0
    /// Länge des Films (Frames)
    var filmDuration = 0

    /// Namen von Personen und Orten für Vorschläge beim Tippen
    var glossary: [String] = []
    /// OT-Taste: Namen nur beim ersten OT einer Person einsetzen (sonst jedes Mal)
    var otNameFirstOnly = true
    /// Schnitt per Taste rastet auf einen EDL-Schnitt ein, wenn er so nah ist (Frames)
    var snapFrames = 12

    enum GroupMode: String, Codable, CaseIterable, Sendable {
        case clip, quelle
        var title: String {
            switch self {
            case .clip: return "gleicher Clip"
            case .quelle: return "gleiche Quelle"
            }
        }
    }

    static let herkunftVorschlaege = ["Feuer und Flamme Film", "ORF-Archiv", "Artlist", "Shutterstock", "Pond5", "Getty Images"]
    static let rechteOptions = ["alle Rechte abgegolten", "nur für diese Produktion"]

    init() {}

    // Ältere Dateien ohne neue Felder weiterhin öffnen
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        header = ((try? c.decodeIfPresent(Header.self, forKey: .header)) ?? nil) ?? Header()
        fps = ((try? c.decodeIfPresent(Int.self, forKey: .fps)) ?? nil) ?? 25
        recordStart = ((try? c.decodeIfPresent(Int.self, forKey: .recordStart)) ?? nil) ?? 0
        categories = ((try? c.decodeIfPresent([Category].self, forKey: .categories)) ?? nil) ?? Category.defaults
        rules = ((try? c.decodeIfPresent([ClipRule].self, forKey: .rules)) ?? nil) ?? ClipRule.defaults
        sources = ((try? c.decodeIfPresent([EDLSource].self, forKey: .sources)) ?? nil) ?? []
        shots = ((try? c.decodeIfPresent([Shot].self, forKey: .shots)) ?? nil) ?? []
        audio = ((try? c.decodeIfPresent([AudioClip].self, forKey: .audio)) ?? nil) ?? []
        rows = ((try? c.decodeIfPresent([Row].self, forKey: .rows)) ?? nil) ?? []
        programEnd = ((try? c.decodeIfPresent(Int.self, forKey: .programEnd)) ?? nil) ?? 0
        groupMode = ((try? c.decodeIfPresent(GroupMode.self, forKey: .groupMode)) ?? nil) ?? .clip
        minSeconds = ((try? c.decodeIfPresent(Int.self, forKey: .minSeconds)) ?? nil) ?? 1
        filmPath = (try? c.decodeIfPresent(String.self, forKey: .filmPath)) ?? nil
        filmStart = ((try? c.decodeIfPresent(Int.self, forKey: .filmStart)) ?? nil) ?? 0
        filmDuration = ((try? c.decodeIfPresent(Int.self, forKey: .filmDuration)) ?? nil) ?? 0
        glossary = ((try? c.decodeIfPresent([String].self, forKey: .glossary)) ?? nil) ?? []
        otNameFirstOnly = ((try? c.decodeIfPresent(Bool.self, forKey: .otNameFirstOnly)) ?? nil) ?? true
        snapFrames = ((try? c.decodeIfPresent(Int.self, forKey: .snapFrames)) ?? nil) ?? 12
    }

    // MARK: Regeln

    func rule(for name: String) -> ClipRule? { rules.first { $0.matches(name) } }

    func category(_ id: UUID?) -> Category? { categories.first { $0.id == id } }

    func category(forTrack track: Int) -> Category {
        categories.first { $0.track == track } ?? categories.first ?? Category.defaults[0]
    }

    /// Quelle eines Shots: Regel, sonst nach Spur.
    func category(of shot: Shot) -> Category {
        if let c = category(rule(for: shot.name)?.categoryID) { return c }
        return category(forTrack: shot.track)
    }

    // MARK: Werte einer Zeile

    /// Shots, die in der Zeile zu sehen sind.
    func shots(of row: Row) -> [Shot] {
        shots.filter { $0.recordOut > row.start && $0.recordIn < row.end }
    }

    func recordIn(_ row: Row) -> Int { row.start }
    func recordOut(_ row: Row) -> Int { row.end }

    /// Sekunden ab Sendungsbeginn (abgeschnitten), wie in der Vorlage hh:mm:ss
    func tcIn(_ row: Row) -> Int { TC.seconds(row.start - recordStart, fps: fps) }
    func tcOut(_ row: Row) -> Int { TC.seconds(row.end - recordStart, fps: fps) }
    func length(_ row: Row) -> Int { max(0, tcOut(row) - tcIn(row)) }

    /// Quelle einer Zeile: von Hand gesetzt, sonst die Quelle, die in der Zeile am längsten zu sehen ist.
    func category(of row: Row) -> Category {
        if let c = category(row.categoryID) { return c }
        var time: [UUID: Int] = [:]
        for s in shots(of: row) {
            let overlap = min(s.recordOut, row.end) - max(s.recordIn, row.start)
            time[category(of: s).id, default: 0] += overlap
        }
        if let best = time.max(by: { $0.value < $1.value })?.key, let c = category(best) { return c }
        return category(forTrack: 1)
    }

    func defaultMotiv(_ row: Row, transcripts: TranscriptLibrary? = nil) -> String {
        guard let s = shots(of: row).first else { return "" }
        if let r = rule(for: s.name), !r.motiv.isEmpty { return r.motiv }
        if let t = transcripts?.match(s.name), let speaker = t.mainSpeakerName {
            return "Interview \(speaker)"
        }
        return s.name
    }

    func motiv(_ row: Row, transcripts: TranscriptLibrary? = nil) -> String {
        row.motiv ?? defaultMotiv(row, transcripts: transcripts)
    }

    func defaultHerkunft(_ row: Row) -> String {
        if let s = shots(of: row).first, let r = rule(for: s.name), !r.herkunft.isEmpty { return r.herkunft }
        return category(of: row).herkunft
    }

    func herkunft(_ row: Row) -> String { row.herkunft ?? defaultHerkunft(row) }
    func rechte(_ row: Row) -> String { row.rechte ?? category(of: row).rechte }

    /// Gesamtlänge der Sendung (Beginn bis Ende des letzten Bildes)
    var totalLength: Int { header.gesamtlaenge ?? autoTotalLength }

    /// Automatische Gesamtlänge: Länge des Films, sonst Ende der Sendung laut EDL bzw. letzter Zeile.
    var autoTotalLength: Int {
        if filmDuration > 0 { return TC.seconds(filmDuration, fps: fps) }
        let end = max(programEnd, rows.map(\.end).max() ?? 0)
        let start = rows.map(\.start).min().map { min($0, recordStart) } ?? recordStart
        return end > start ? TC.seconds(end - start, fps: fps) : 0
    }

    /// Herkunft-Vorschläge: Vorbelegungen, Bekanntes und schon Verwendetes
    var knownHerkunft: [String] {
        var seen = Set<String>()
        return (categories.map(\.herkunft) + rules.map(\.herkunft) + rows.compactMap(\.herkunft) + Self.herkunftVorschlaege)
            .filter { !$0.isEmpty && seen.insert($0.lowercased()).inserted }
    }

    // MARK: EDL einlesen

    /// Übernimmt neue EDLs (ersetzt die bisherigen) und bildet die Zeilen neu.
    mutating func importEDLs(_ list: [EDLSource]) {
        sources = list
        rows = []
        rebuild(resetStart: true)
    }

    /// Baut Bildspur und Zeilen aus den EDLs neu auf (z. B. nach geänderten Regeln).
    /// Von Hand bearbeitete Zeilen bleiben erhalten.
    mutating func rebuild(resetStart: Bool = false) {
        struct Piece { var event: EDLEvent; var track: Int; var order: Int }
        var pieces: [Piece] = []
        var audioClips: [AudioClip] = []
        var order = 0
        var end = 0
        for item in sources {
            for e in item.edl.events {
                order += 1
                if let vt = e.videoTrack {
                    end = max(end, e.recordOut)
                    let name = e.displayName
                    if rule(for: name)?.ignore == true || rule(for: e.reel)?.ignore == true { continue }
                    guard e.recordOut > e.recordIn else { continue }
                    pieces.append(Piece(event: e, track: item.track ?? vt, order: order))
                }
                let c = e.channel.uppercased()
                if (c.hasPrefix("A") || c == "B"), e.recordOut > e.recordIn {
                    audioClips.append(AudioClip(name: e.displayName, recordIn: e.recordIn,
                                                recordOut: e.recordOut, sourceIn: e.sourceIn))
                }
            }
        }

        // Sichtbares Bild: höhere Spur gewinnt; auf derselben Spur das später beginnende (Überlagerung).
        let bounds = Array(Set(pieces.flatMap { [$0.event.recordIn, $0.event.recordOut] })).sorted()
        var result: [Shot] = []
        for (a, b) in zip(bounds, bounds.dropFirst()) {
            var best: Piece?
            for p in pieces where p.event.recordIn <= a && p.event.recordOut >= b {
                if let cur = best {
                    let better = p.track > cur.track
                        || (p.track == cur.track && (p.event.recordIn > cur.event.recordIn
                            || (p.event.recordIn == cur.event.recordIn && p.order > cur.order)))
                    if better { best = p }
                } else {
                    best = p
                }
            }
            guard let w = best else { continue }   // Schwarz / Lücke
            let e = w.event
            let src = e.sourceIn + (a - e.recordIn)
            if var last = result.last, last.reel == e.reel, last.name == e.displayName, last.track == w.track,
               last.recordOut == a, last.sourceIn + (a - last.recordIn) == src {
                last.recordOut = b
                result[result.count - 1] = last
            } else {
                result.append(Shot(name: e.displayName, reel: e.reel, track: w.track,
                                   recordIn: a, recordOut: b, sourceIn: src))
            }
        }

        shots = result
        programEnd = end
        var seen = Set<String>()
        audio = audioClips.filter { seen.insert("\($0.name)|\($0.recordIn)|\($0.sourceIn)").inserted }
            .sorted { $0.recordIn < $1.recordIn }
        if resetStart, let first = shots.first?.recordIn {
            recordStart = (first / (3600 * fps)) * 3600 * fps   // auf volle Stunde, z. B. 01:00:00:00
        }
        regroup()
    }

    // MARK: Zeilen bilden

    /// Schlüssel, nach dem benachbarte Shots automatisch zu einer Zeile zusammengefasst werden.
    private func groupKey(_ s: Shot) -> String {
        let c = category(of: s)
        if let r = rule(for: s.name), !r.motiv.isEmpty { return "\(c.id)|m:\(r.motiv.lowercased())" }
        switch groupMode {
        case .clip: return "\(c.id)|n:\(s.name.lowercased())"
        case .quelle: return "\(c.id)"
        }
    }

    /// Bildet automatische Zeilen aus den Shots. Von Hand bearbeitete Zeilen bleiben, wie sie sind;
    /// automatische Zeilen füllen nur, was dazwischen frei ist.
    mutating func regroup() {
        let manual = rows.filter(\.hasOverrides).sorted { $0.start < $1.start }

        // freie Stücke der Shots (nicht von Hand-Zeilen belegt)
        struct Piece { var start: Int; var end: Int; var key: String }
        var pieces: [Piece] = []
        for s in shots {
            var segs = [(s.recordIn, s.recordOut)]
            for m in manual where m.end > s.recordIn && m.start < s.recordOut {
                segs = segs.flatMap { seg -> [(Int, Int)] in
                    var out: [(Int, Int)] = []
                    if seg.0 < m.start { out.append((seg.0, min(seg.1, m.start))) }
                    if seg.1 > m.end { out.append((max(seg.0, m.end), seg.1)) }
                    return out
                }
            }
            let key = groupKey(s)
            for seg in segs where seg.1 > seg.0 { pieces.append(Piece(start: seg.0, end: seg.1, key: key)) }
        }

        var auto: [Row] = []
        var lastKey = ""
        for p in pieces {
            if let last = auto.last, last.end == p.start, lastKey == p.key {
                auto[auto.count - 1].end = p.end
            } else {
                auto.append(Row(start: p.start, end: p.end))
                lastKey = p.key
            }
        }

        // Ganz kurze automatische Zeilen (z. B. Blitzschnitte) an die vorige Zeile gleicher Quelle hängen
        let minFrames = minSeconds * fps
        var merged: [Row] = []
        for r in auto {
            if r.end - r.start < minFrames, let prev = merged.last, prev.end == r.start,
               category(of: prev).id == category(of: r).id {
                merged[merged.count - 1].end = r.end
            } else {
                merged.append(r)
            }
        }
        rows = (manual + merged).sorted { $0.start < $1.start }
    }

    // MARK: Bearbeiten

    /// Mehrere Zeilen zu einer zusammenfassen (vom Anfang der ersten bis zum Ende der letzten).
    /// Angaben der ersten Zeile bleiben.
    mutating func merge(_ ids: Set<UUID>) {
        let idx = rows.indices.filter { ids.contains(rows[$0].id) }
        guard let lo = idx.min(), let hi = idx.max(), lo < hi else { return }
        var m = rows[lo]
        m.end = rows[hi].end
        m.manual = true
        rows.replaceSubrange(lo...hi, with: [m])
    }

    /// Zeilen an den Schnitten der EDL wieder aufteilen.
    mutating func split(_ ids: Set<UUID>) {
        var out: [Row] = []
        for r in rows {
            let parts = shots(of: r)
            guard ids.contains(r.id), parts.count > 1 else { out.append(r); continue }
            for (k, s) in parts.enumerated() {
                var n = Row(start: max(s.recordIn, r.start), end: min(s.recordOut, r.end), manual: true)
                if k == 0 { n.id = r.id; n.categoryID = r.categoryID; n.herkunft = r.herkunft; n.rechte = r.rechte }
                out.append(n)
            }
        }
        rows = out
    }

    /// Zeilen dort trennen, wo die Quelle wechselt (z. B. Archivschnitt mitten in einer Szene).
    mutating func splitBySource(_ ids: Set<UUID>?) {
        var out: [Row] = []
        for r in rows {
            guard ids == nil || ids!.contains(r.id) else { out.append(r); continue }
            var pieces: [(start: Int, end: Int, cat: UUID)] = []
            for s in shots(of: r) {
                let a = max(s.recordIn, r.start), b = min(s.recordOut, r.end)
                let c = category(of: s).id
                if let last = pieces.last, last.cat == c, last.end == a {
                    pieces[pieces.count - 1].end = b
                } else {
                    pieces.append((a, b, c))
                }
            }
            guard pieces.count > 1 else { out.append(r); continue }
            // Ränder der Zeile behalten (Lücken ohne Bild gehören zum Nachbarn)
            pieces[0].start = r.start
            pieces[pieces.count - 1].end = r.end
            for (k, p) in pieces.enumerated() {
                if k == 0 {
                    var n = r
                    n.end = p.end
                    n.categoryID = nil
                    n.manual = true
                    out.append(n)
                } else {
                    out.append(Row(start: p.start, end: p.end, manual: true))
                }
            }
        }
        rows = out
    }

    /// Schnitt bei `frame`: teilt die Zeile, in der er liegt. Liefert die neue (hintere) Zeile.
    mutating func cut(at frame: Int) -> UUID? {
        guard let i = rows.firstIndex(where: { $0.start < frame && $0.end > frame }) else { return nil }
        var front = rows[i]
        front.end = frame
        front.manual = true
        let back = Row(start: frame, end: rows[i].end, manual: true)
        rows.replaceSubrange(i...i, with: [front, back])
        return back.id
    }

    /// Nächster EDL-Schnitt in der Nähe (zum Einrasten), sonst der Frame selbst.
    func snap(_ frame: Int) -> Int {
        guard snapFrames > 0 else { return frame }
        var best = frame
        var dist = snapFrames + 1
        for s in shots {
            for b in [s.recordIn, s.recordOut] where abs(b - frame) < dist {
                best = b
                dist = abs(b - frame)
            }
        }
        return best
    }

    /// Grenze zwischen einer Zeile und ihrer Nachfolgerin verschieben (beide passen sich an).
    mutating func setEnd(_ id: UUID, to frame: Int) {
        guard let i = rows.firstIndex(where: { $0.id == id }) else { return }
        let lo = rows[i].start + 1
        let hi = i + 1 < rows.count ? rows[i + 1].end - 1 : Int.max
        let f = min(max(frame, lo), hi)
        if i + 1 < rows.count, rows[i + 1].start == rows[i].end {
            rows[i + 1].start = f
            rows[i + 1].manual = true
        }
        rows[i].end = f
        rows[i].manual = true
    }

    mutating func setStart(_ id: UUID, to frame: Int) {
        guard let i = rows.firstIndex(where: { $0.id == id }) else { return }
        if i > 0, rows[i - 1].end == rows[i].start {
            setEnd(rows[i - 1].id, to: frame)
            return
        }
        let lo = i > 0 ? rows[i - 1].end : 0
        rows[i].start = min(max(frame, lo), rows[i].end - 1)
        rows[i].manual = true
    }

    /// Zeile entfernen; ihre Zeit geht an die vorige (sonst die nächste) Zeile.
    mutating func remove(_ ids: Set<UUID>) {
        for id in ids {
            guard let i = rows.firstIndex(where: { $0.id == id }) else { continue }
            let r = rows.remove(at: i)
            if i > 0, rows[i - 1].end == r.start {
                rows[i - 1].end = r.end
                rows[i - 1].manual = true
            } else if i < rows.count, rows[i].start == r.end {
                rows[i].start = r.start
                rows[i].manual = true
            }
        }
    }

    /// Film ohne EDL: eine Zeile über den ganzen Film, die dann per Schnitt-Taste geteilt wird.
    mutating func startLoggingIfEmpty() {
        guard rows.isEmpty, filmDuration > 0 else { return }
        if sources.isEmpty { recordStart = filmStart }
        rows = [Row(start: filmStart, end: filmStart + filmDuration, manual: true)]
    }

    /// Ton-Stücke, die im Bereich einer Zeile liegen (für Transkript-Text).
    func audio(in row: Row) -> [AudioClip] {
        audio.filter { $0.recordOut > row.start && $0.recordIn < row.end }
    }

    func row(at frame: Int) -> Row? { rows.first { $0.start <= frame && $0.end > frame } }

    /// Ende des Films (Frames): Länge des geladenen Films, sonst Ende der Sendung laut EDL
    var filmEnde: Int? {
        if filmDuration > 0 { return filmStart + filmDuration }
        if let g = header.gesamtlaenge { return recordStart + g * fps }
        return programEnd > 0 ? programEnd : nil
    }

    /// Letzte Zeile mit dem Ende des Films abschließen.
    mutating func letzteZeileBisFilmende() {
        guard let ende = filmEnde, let i = rows.indices.last, ende > rows[i].start else { return }
        rows[i].end = ende
        rows[i].manual = true
    }
}
