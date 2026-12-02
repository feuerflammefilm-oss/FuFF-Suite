import Foundation

/// Eine Zeile aus dem FuFF-Transcribe-Export (CSV: Start;Ende;Sprecher;Text).
struct Utterance: Codable, Hashable {
    var start: Double          // Sekunden ab Filmbeginn
    var end: Double
    var speaker: String        // wie in Transcribe benannt („Sprecher 1“ oder ein echter Name)
    var text: String
}

enum TranscriptError: LocalizedError {
    case format(String)
    var errorDescription: String? {
        switch self { case .format(let s): return s }
    }
}

enum TranscriptCSV {
    /// "MM:SS", "H:MM:SS", auch mit Nachkommastellen ("01:02.5" / "01:02,5").
    static func seconds(_ s: String) -> Double? {
        let t = s.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")
        let parts = t.split(separator: ":").map(String.init)
        guard (2...3).contains(parts.count) else { return Double(t) }
        var total = 0.0
        for p in parts {
            guard let v = Double(p), v >= 0 else { return nil }
            total = total * 60 + v
        }
        return total
    }

    /// CSV-Felder lesen (Trennzeichen ; oder , oder Tab, Anführungszeichen mit "" als Escape, Umbrüche in Feldern).
    static func rows(_ text: String) -> [[String]] {
        var s = text
        if s.hasPrefix("\u{FEFF}") { s.removeFirst() }
        let firstLine = s.prefix { !$0.isNewline }
        let sep: Character = firstLine.contains(";") ? ";" : (firstLine.contains("\t") ? "\t" : ",")
        var rows: [[String]] = []
        var row: [String] = []
        var field = ""
        var quoted = false
        var it = Array(s)
        it.append("\n")
        var i = 0
        while i < it.count {
            let c = it[i]
            if quoted {
                if c == "\"" {
                    if i + 1 < it.count && it[i + 1] == "\"" { field.append("\""); i += 1 } else { quoted = false }
                } else { field.append(c) }
            } else if c == "\"" && field.isEmpty {
                quoted = true
            } else if c == sep {
                row.append(field); field = ""
            } else if c.isNewline {
                row.append(field); field = ""
                if !(row.count == 1 && row[0].trimmingCharacters(in: .whitespaces).isEmpty) { rows.append(row) }
                row = []
            } else {
                field.append(c)
            }
            i += 1
        }
        return rows
    }

    static func parse(_ url: URL) throws -> [Utterance] {
        let data = try Data(contentsOf: url)
        guard let text = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .windowsCP1252) else {
            throw TranscriptError.format("\(url.lastPathComponent): Text nicht lesbar")
        }
        return try parse(text: text, name: url.lastPathComponent)
    }

    static func parse(text: String, name: String) throws -> [Utterance] {
        var rows = rows(text)
        guard let head = rows.first else { throw TranscriptError.format("\(name): leer") }
        let lower = head.map { $0.lowercased().trimmingCharacters(in: .whitespaces) }
        func col(_ names: [String]) -> Int? { lower.firstIndex { names.contains($0) } }
        let iStart = col(["start", "beginn", "von"]), iEnd = col(["ende", "end", "bis"])
        let iSpk = col(["sprecher", "speaker", "person"]), iText = col(["text", "inhalt"])
        guard let iStart, let iText else {
            throw TranscriptError.format("\(name): Spalten „Start“ und „Text“ fehlen – bitte in FuFF Transcribe als „Tabelle (CSV)“ exportieren")
        }
        rows.removeFirst()
        var out: [Utterance] = []
        for r in rows {
            guard r.count > max(iStart, iText), let st = seconds(r[iStart]) else { continue }
            let en = iEnd.flatMap { $0 < r.count ? seconds(r[$0]) : nil } ?? st
            let sp = iSpk.flatMap { $0 < r.count ? r[$0].trimmingCharacters(in: .whitespaces) : nil } ?? ""
            let tx = r[iText].trimmingCharacters(in: .whitespacesAndNewlines)
            if tx.isEmpty { continue }
            out.append(Utterance(start: st, end: max(st, en), speaker: sp, text: tx))
        }
        guard !out.isEmpty else { throw TranscriptError.format("\(name): keine Textzeilen gefunden") }
        return out.sorted { $0.start < $1.start }
    }

    /// Stimmen die Zeiten zweier Transkripte überein? (Übersetzung aus Transcribe behält die Zeiten.)
    static func sameTiming(_ a: [Utterance], _ b: [Utterance]) -> Bool {
        guard !a.isEmpty, a.count == b.count else { return false }
        return zip(a, b).allSatisfy { abs($0.start - $1.start) < 1.01 }
    }
}
