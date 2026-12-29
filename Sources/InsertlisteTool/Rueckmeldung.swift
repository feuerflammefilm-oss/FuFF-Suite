import FuFFCore
import Foundation

// Word-Datei lesen (wie in der FuFF Dialogliste) und die Rückmeldung der Redaktion einarbeiten.

enum DocxReader {
    /// Absätze und Tabellenzeilen (Zellen mit Tab getrennt) in Dokumentreihenfolge.
    static func lines(_ url: URL) throws -> [String] {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("docx-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try Shell.run("/usr/bin/ditto", ["-x", "-k", url.path, dir.path])
        let xml = dir.appendingPathComponent("word/document.xml")
        guard FileManager.default.fileExists(atPath: xml.path) else {
            throw TranscriptError.format("\(url.lastPathComponent): keine Word-Datei (.docx) – alte .doc bitte in Word als .docx sichern")
        }
        let doc = try XMLDocument(contentsOf: xml, options: [])
        guard let body = doc.rootElement()?.kids("body").first else { return [] }
        var out: [String] = []
        func paraText(_ p: XMLElement) -> String {
            var s = ""
            func walk(_ n: XMLNode) {
                guard let e = n as? XMLElement else { return }
                switch e.localName {
                case "t": s += e.stringValue ?? ""
                case "tab": s += "\t"
                case "br", "cr": s += "\n"
                default: e.children?.forEach(walk)
                }
            }
            walk(p)
            return s
        }
        func block(_ e: XMLElement) {
            switch e.localName {
            case "p":
                for l in paraText(e).components(separatedBy: "\n") { out.append(l) }
            case "tbl":
                for tr in e.kids("tr") {
                    let cells = tr.kids("tc").map { tc in
                        tc.kids("p").map(paraText).joined(separator: " ").trimmingCharacters(in: .whitespaces)
                    }
                    out.append(cells.joined(separator: "\t"))
                }
            case "sdt":
                e.kids("sdtContent").forEach { c in (c.children ?? []).compactMap { $0 as? XMLElement }.forEach(block) }
            default: break
            }
        }
        (body.children ?? []).compactMap { $0 as? XMLElement }.forEach(block)
        return out
    }
}

enum Shell {
    static func run(_ tool: String, _ args: [String]) throws {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: tool)
        p.arguments = args
        p.standardOutput = FileHandle.nullDevice
        let err = Pipe()
        p.standardError = err
        try p.run()
        p.waitUntilExit()
        guard p.terminationStatus == 0 else {
            let msg = String(decoding: err.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
            throw TranscriptError.format("\(URL(fileURLWithPath: tool).lastPathComponent) fehlgeschlagen: \(msg)")
        }
    }
}

extension XMLElement {
    func kids(_ name: String) -> [XMLElement] {
        (children ?? []).compactMap { $0 as? XMLElement }.filter { $0.localName == name }
    }
}

/// Zeilen der Abspann-Tabelle bzw. des Abspann-Textes: „Kamera: Name, Name“
enum Abspann {
    static func zeilen(_ text: String) -> [(rolle: String, namen: String)] {
        text.components(separatedBy: .newlines).compactMap { raw in
            let l = raw.trimmingCharacters(in: .whitespaces)
            guard !l.isEmpty else { return nil }
            if let r = l.range(of: ":") {
                return (String(l[..<r.lowerBound]).trimmingCharacters(in: .whitespaces),
                        String(l[r.upperBound...]).trimmingCharacters(in: .whitespaces))
            }
            return ("", l)
        }
    }
}

extension InsertProjekt {
    struct Bericht {
        var geaendert = 0, neu = 0, fehlt = 0, abspann = false
        var text: String {
            if geaendert + neu + fehlt == 0 && !abspann { return "Keine Änderungen in der Rückmeldung." }
            var t: [String] = []
            if geaendert > 0 { t.append("\(geaendert) Einträge geändert") }
            if neu > 0 { t.append("\(neu) neu") }
            if fehlt > 0 { t.append("\(fehlt) fehlen in der Rückmeldung (bleiben in der Liste, markiert)") }
            if abspann { t.append("Abspann geändert") }
            return t.joined(separator: " · ") + ".\nGeänderte Einträge sind orange markiert – ansehen und „Erledigt“ drücken."
        }
    }

    /// Exportierte Insertliste (Word), von der Redaktion bearbeitet, wieder einlesen.
    /// Änderungen werden übernommen und je Eintrag beschrieben (`aenderung`), damit man sie prüfen kann.
    /// Ist die Liste leer, wird die Word-Datei einfach übernommen.
    mutating func rueckmeldung(lines: [String]) throws -> Bericht {
        // art nil = Liste ohne Spalte „Art“ (Export ab 0.9.2): Art und Bemerkung bleiben wie in der eigenen Liste
        struct Zeile { var tc: String; var art: InsertArt?; var z1: String; var z2: String; var bem: String? }
        var mitArt = true
        var zeilen: [Zeile] = []
        var abspannZeilen: [String] = []
        var abspannTCText: String?
        var imAbspann = false
        var tabelleGefunden = false
        for l in lines {
            let c = l.components(separatedBy: "\t").map { $0.trimmingCharacters(in: .whitespaces) }
            if l.trimmingCharacters(in: .whitespaces).lowercased().hasPrefix("(abspann") {
                imAbspann = true
                if let r = l.range(of: #"\d{1,2}:\d{2}(:\d{2})?"#, options: .regularExpression) { abspannTCText = String(l[r]) }
                continue
            }
            if imAbspann {
                if c.count >= 2 {
                    if c[0].lowercased() == "funktion" && c[1].lowercased() == "namen" { continue }   // Kopfzeile
                    abspannZeilen.append(c[0].isEmpty ? c[1] : "\(c[0]): \(c[1])")
                } else if !c[0].isEmpty {
                    abspannZeilen.append(c[0])
                }
                continue
            }
            if c.count >= 2, c[0].lowercased() == "timecode" {
                tabelleGefunden = true
                mitArt = c[1].lowercased() == "art"
                continue
            }
            guard c[0].isEmpty || TCFormat.parse(c[0], rate: rate) != nil else { continue }
            if mitArt {
                guard c.count >= 3, let art = InsertArt.from(c[1]) else { continue }
                zeilen.append(Zeile(tc: c[0], art: art, z1: c[2], z2: c.count > 3 ? c[3] : "", bem: c.count > 4 ? c[4] : ""))
            } else {
                guard tabelleGefunden, c.count >= 2, !(c[0].isEmpty && c[1].isEmpty) else { continue }
                zeilen.append(Zeile(tc: c[0], art: nil, z1: c[1], z2: c.count > 2 ? c[2] : "", bem: nil))
            }
        }
        guard tabelleGefunden || !zeilen.isEmpty else {
            throw TranscriptError.format("In der Word-Datei wurde keine Insertliste gefunden (Tabelle „Timecode | Name / Titel / Ort | …“).")
        }

        var b = Bericht()
        let leer = inserts.isEmpty
        let alt = sortiert.filter { !$0.isEmpty }
        var paare: [(Zeile, Insert.ID?)] = []
        if alt.count == zeilen.count {
            paare = zip(zeilen, alt).map { ($0, $1.id) }
        } else {
            var benutzt = Set<Insert.ID>()
            for z in zeilen {
                let kandidat = alt.first { !benutzt.contains($0.id) && (z.art == nil || $0.art == z.art) && tcString($0.tc) == z.tc }
                    ?? alt.first { !benutzt.contains($0.id) && (z.art == nil || $0.art == z.art) && $0.zeile1 == z.z1 }
                    ?? alt.first { !benutzt.contains($0.id) && $0.zeile1 == z.z1 && $0.zeile2 == z.z2 }
                if let k = kandidat { benutzt.insert(k.id) }
                paare.append((z, kandidat?.id))
            }
        }
        var gesehen = Set<Insert.ID>()
        for (z, id) in paare {
            let neuTC: Int? = z.tc.isEmpty ? nil : parseTC(z.tc)
            guard let id, let i = inserts.firstIndex(where: { $0.id == id }) else {
                var e = Insert(art: z.art ?? .person, tc: neuTC, zeile1: z.z1, zeile2: z.z2, bemerkung: z.bem ?? "")
                if !leer { e.aenderung = "Neu in der Rückmeldung der Redaktion"; b.neu += 1 }
                inserts.append(e)
                continue
            }
            gesehen.insert(id)
            var e = inserts[i]
            var d: [String] = []
            func vgl(_ name: String, _ vorher: String, _ nachher: String) {
                if vorher != nachher { d.append("\(name): „\(vorher)“ → „\(nachher)“") }
            }
            vgl("Timecode", tcString(e.tc), z.tc)
            if tcString(e.tc) != z.tc { e.tc = neuTC }
            if let a = z.art, e.art != a { d.append("Art: \(e.art.label) → \(a.label)"); e.art = a }
            vgl(e.art.feld1, e.zeile1, z.z1); e.zeile1 = z.z1
            vgl(e.art.feld2, e.zeile2, z.z2); e.zeile2 = z.z2
            if let bem = z.bem { vgl("Bemerkung", e.bemerkung, bem); e.bemerkung = bem }
            if !d.isEmpty { e.aenderung = "Redaktion: " + d.joined(separator: " · "); b.geaendert += 1 }
            inserts[i] = e
        }
        for e in alt where !gesehen.contains(e.id) {
            guard let i = inserts.firstIndex(where: { $0.id == e.id }) else { continue }
            inserts[i].aenderung = "Fehlt in der Rückmeldung der Redaktion – gestrichen?"
            b.fehlt += 1
        }
        let neuAbspann = abspannZeilen.joined(separator: "\n")
        let altNorm = Abspann.zeilen(abspann).map { $0.rolle.isEmpty ? $0.namen : "\($0.rolle): \($0.namen)" }.joined(separator: "\n")
        if neuAbspann != altNorm && !(neuAbspann.isEmpty && abspannTCText == nil) {
            if !leer && !abspann.isEmpty { abspannAenderung = "Vorher:\n" + abspann; b.abspann = true }
            abspann = neuAbspann
        }
        if let t = abspannTCText, let f = parseTC(t), tcString(abspannTC) != tcString(f) { abspannTC = f }
        return b
    }
}
