import FuFFCore
import Foundation

/// Eine Person aus der Insertliste (Namenseinblendung).
struct Person: Codable, Hashable, Identifiable {
    var id: String { name }
    var name: String
    var funktion: String = ""
    var zeit: Double? = nil        // Sekunden ab Filmbeginn, falls die Insertliste Timecodes hat
}

struct InsertResult {
    var personen: [Person] = []
    var titel: [String] = []
    var abspann: [(rolle: String, namen: [String])] = []
    var warnungen: [String] = []
}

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

enum Insertliste {
    /// Timecode am Zeilenanfang: HH:MM:SS:FF, HH:MM:SS oder MM:SS (Filmzeit oder Band-Timecode).
    private static let tcRE = try! NSRegularExpression(
        pattern: #"^\s*(\d{1,2}):(\d{2})(?::(\d{2}))?(?:[:;.,](\d{2}))?\b\s*(?:\-|–|\||:)?\s*"#)

    /// Zeit in Sekunden; `filmStart` (Sekunden) wird abgezogen, wenn der Timecode offensichtlich Band-Timecode ist.
    static func time(in line: String, filmStart: Double) -> (seconds: Double, rest: String)? {
        let ns = line as NSString
        guard let m = tcRE.firstMatch(in: line, range: NSRange(location: 0, length: ns.length)) else { return nil }
        func g(_ i: Int) -> Int? {
            let r = m.range(at: i); return r.location == NSNotFound ? nil : Int(ns.substring(with: r))
        }
        guard let a = g(1), let b = g(2) else { return nil }
        var sec: Double
        if let c = g(3) { sec = Double(a * 3600 + b * 60 + c) } else { sec = Double(a * 60 + b) }
        if g(4) != nil && g(3) == nil { return nil }       // „12:30.45“ o. ä. – kein eindeutiger Timecode
        if sec >= filmStart && filmStart > 0 { sec -= filmStart }
        let rest = ns.substring(from: m.range.location + m.range.length).trimmingCharacters(in: .whitespaces)
        return (sec, rest)
    }

    static func parse(_ url: URL, filmStart: Double) throws -> InsertResult {
        parse(lines: try DocxReader.lines(url), filmStart: filmStart)
    }

    static func parse(lines raw: [String], filmStart: Double) -> InsertResult {
        var res = InsertResult()
        let lines = raw.map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        let iAbspann = lines.firstIndex { $0.lowercased().hasPrefix("(abspann") } ?? lines.count
        let main = Array(lines[..<iAbspann])

        // Abspann: Rolle / Namen (Paare)
        let ab = Array(lines[min(lines.count, iAbspann + 1)...])
        var j = 0
        while j + 1 < ab.count {
            res.abspann.append((ab[j], ab[j + 1].components(separatedBy: CharacterSet(charactersIn: ",;")).map {
                $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }))
            j += 2
        }

        // Variante 1: Einträge mit Timecode
        let timed = main.enumerated().compactMap { i, l in time(in: l, filmStart: filmStart).map { (i, $0) } }
        if !timed.isEmpty {
            for (n, (i, t)) in timed.enumerated() {
                let next = n + 1 < timed.count ? timed[n + 1].0 : main.count
                var parts = t.rest.components(separatedBy: CharacterSet(charactersIn: "\t|/")).map {
                    $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
                if parts.count == 1, let r = parts[0].range(of: #"\s[–-]\s"#, options: .regularExpression) {
                    parts = [String(parts[0][..<r.lowerBound]), String(parts[0][r.upperBound...])]
                }
                // Folgezeilen bis zum nächsten Timecode gehören dazu (Name / Funktion untereinander)
                parts += main[(i + 1)..<next].filter { !$0.lowercased().hasPrefix("(") }
                guard let name = parts.first else { continue }
                res.personen.append(Person(name: name, funktion: parts.dropFirst().joined(separator: ", "),
                                           zeit: t.seconds))
            }
            return res
        }

        // Variante 2 (wie NHM): „(Titel)“, Titelzeilen, „Ein Film von …“, dann Paare Name / Funktion
        var k = 0
        if let it = main.firstIndex(where: { $0.lowercased().hasPrefix("(titel") }) {
            k = it + 1
            while k < main.count && !main[k].lowercased().hasPrefix("ein film von") { res.titel.append(main[k]); k += 1 }
            if k < main.count { k += 1 }
        } else if let f = main.firstIndex(where: { $0.lowercased().hasPrefix("ein film von") }) {
            k = f + 1
        } else {
            k = main.first.map { $0.lowercased().hasPrefix("insertliste") ? 1 : 0 } ?? 0
        }
        let rest = Array(main[min(k, main.count)...]).filter { !$0.hasPrefix("(") }
        if rest.count % 2 == 1 {
            res.warnungen.append("Insertliste: ungerade Zahl von Zeilen – „\(rest.last ?? "")“ hat keine Funktion")
        }
        var p = 0
        while p < rest.count {
            let cells = rest[p].components(separatedBy: "\t").filter { !$0.isEmpty }
            if cells.count >= 2 {                 // Tabelle: Name | Funktion in einer Zeile
                res.personen.append(Person(name: cells[0], funktion: cells[1])); p += 1; continue
            }
            let f = p + 1 < rest.count ? rest[p + 1] : ""
            res.personen.append(Person(name: rest[p], funktion: f))
            p += 2
        }
        if res.personen.isEmpty { res.warnungen.append("Insertliste: keine Namen gefunden") }
        return res
    }

    /// Vorschläge für Produktionsdaten aus dem Abspann (Sprecher/in, Regie, Buch).
    static func suggestions(_ r: InsertResult) -> [String: String] {
        var out: [String: String] = [:]
        for (rolle, namen) in r.abspann {
            let l = rolle.lowercased()
            let v = namen.joined(separator: ", ")
            if l.hasPrefix("sprecher") { out["sprecher"] = v }
            else if l == "regie" || l.hasPrefix("regie ") { out["regie"] = v }
            else if l.hasPrefix("buch") || l.hasPrefix("autor") || l.hasPrefix("gestaltung") { out["autor"] = v }
        }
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
