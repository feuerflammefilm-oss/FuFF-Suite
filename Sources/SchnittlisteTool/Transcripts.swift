import Foundation

/// Transkripte aus FuFF Transcribe (nur die Felder, die hier gebraucht werden).
struct LinkedTranscript: Decodable, Identifiable, Sendable {
    struct Word: Decodable, Sendable { var text: String; var start: Double; var end: Double }
    struct Utterance: Decodable, Sendable {
        var speaker: Int
        var start: Double
        var end: Double
        var text: String
        var words: [Word]
    }

    var id: UUID
    var title: String
    var sourcePath: String
    var speakerNames: [Int: String]?
    var utterances: [Utterance]
    var startTimecode: Double?

    var fileStem: String {
        ((sourcePath as NSString).lastPathComponent as NSString).deletingPathExtension
    }

    func name(for speaker: Int) -> String {
        if let n = speakerNames?[speaker], !n.trimmingCharacters(in: .whitespaces).isEmpty { return n }
        return "Sprecher \(speaker)"
    }

    /// Sprecher mit dem meisten Text – nur wenn er einen echten Namen hat.
    var mainSpeakerName: String? {
        var count: [Int: Int] = [:]
        for u in utterances { count[u.speaker, default: 0] += u.text.count }
        guard let top = count.max(by: { $0.value < $1.value })?.key,
              let n = speakerNames?[top], !n.trimmingCharacters(in: .whitespaces).isEmpty else { return nil }
        return n
    }

    /// Gesprochener Text zwischen zwei Quell-Timecodes (in Sekunden, inklusive Start-Timecode).
    func text(fromSource a: Double, to b: Double) -> [(speaker: String, text: String)] {
        let offset = startTimecode ?? 0
        let lo = a - offset, hi = b - offset
        var out: [(speaker: String, text: String)] = []
        for u in utterances where u.end > lo && u.start < hi {
            let words: [String]
            if u.words.isEmpty {
                words = [u.text]
            } else {
                words = u.words.filter { ($0.start + $0.end) / 2 >= lo && ($0.start + $0.end) / 2 < hi }.map(\.text)
            }
            let t = words.joined().trimmingCharacters(in: .whitespacesAndNewlines)
            guard !t.isEmpty else { continue }
            let name = name(for: u.speaker)
            if let last = out.last, last.0 == name {
                out[out.count - 1].1 += " " + t
            } else {
                out.append((name, t))
            }
        }
        return out
    }
}

/// Alle Transkripte von FuFF Transcribe, zugeordnet über den Dateinamen.
struct TranscriptLibrary: Sendable {
    var transcripts: [LinkedTranscript] = []

    static var folder: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Transcribe Anything/Transcripts", isDirectory: true)
    }

    /// - projekt: Transkript-Ordner des Projekts (Transkripte gehören zum Projekt); dazu die älteren ohne Projekt
    static func load(projekt: URL? = nil) -> TranscriptLibrary {
        let fm = FileManager.default
        let files = ((projekt.flatMap { try? fm.contentsOfDirectory(at: $0, includingPropertiesForKeys: nil) }) ?? [])
            + ((try? fm.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? [])
        let decoder = JSONDecoder()
        let list = files.filter { $0.pathExtension == "json" }
            .compactMap { try? decoder.decode(LinkedTranscript.self, from: Data(contentsOf: $0)) }
        return TranscriptLibrary(transcripts: list)
    }

    /// Vergleichsform: klein, ohne Endung, Umlaute in EDLs gehen oft verloren ("?").
    private static func key(_ s: String) -> String {
        var k = s.lowercased()
        if let r = k.range(of: #"\.new\.\d+$"#, options: .regularExpression) { k.removeSubrange(r) }
        let ext = (k as NSString).pathExtension
        if !ext.isEmpty, ext.count <= 4, Int(ext) == nil { k = (k as NSString).deletingPathExtension }
        return k
    }

    private static func same(_ clip: String, _ file: String) -> Bool {
        let a = key(clip), b = key(file)
        if a == b { return true }
        guard a.count == b.count, a.contains("?") else { return false }
        let wildcard: Character = "?"
        for (x, y) in zip(Array(a), Array(b)) where x != y && x != wildcard && y != wildcard {
            return false
        }
        return true
    }

    func match(_ clipName: String) -> LinkedTranscript? {
        transcripts.first { Self.same(clipName, $0.fileStem) || Self.same(clipName, $0.title) }
    }

    /// Transkript des fertigen Films (gleicher Dateiname wie der geladene Film).
    func film(_ p: Project) -> LinkedTranscript? {
        guard let path = p.filmPath else { return nil }
        let stem = ((path as NSString).lastPathComponent as NSString).deletingPathExtension
        return transcripts.first { Self.same(stem, $0.fileStem) }
    }

    /// Text im Film-Transkript zwischen zwei Sendungs-Timecodes (Frames).
    private func filmText(_ t: LinkedTranscript, _ p: Project, from a: Int, to b: Int) -> [(speaker: String, text: String)] {
        let offset = t.startTimecode ?? 0
        let fa = Double(a - p.filmStart) / Double(p.fps) + offset
        let fb = Double(b - p.filmStart) / Double(p.fps) + offset
        return t.text(fromSource: fa, to: fb)
    }

    /// Wer gerade spricht (Film-Transkript oder Ton-Clips der EDL).
    func speaker(at frame: Int, project p: Project) -> (speaker: String, text: String)? {
        let window = p.fps * 2
        if let t = film(p) {
            return filmText(t, p, from: frame - window / 2, to: frame + window).first
        }
        let probe = Row(start: frame - window / 2, end: frame + window)
        return spoken(in: probe, project: p).first
    }

    /// Was in einer Zeile gesprochen wird (Film-Transkript, sonst Ton-Clips, die zu einem Transkript passen).
    func spoken(in row: Row, project p: Project) -> [(speaker: String, text: String)] {
        let a = p.recordIn(row), b = p.recordOut(row)
        if let t = film(p) { return filmText(t, p, from: a, to: b) }
        var out: [(speaker: String, text: String)] = []
        for clip in p.audio(in: row) {
            guard let t = match(clip.name) else { continue }
            let from = max(a, clip.recordIn), to = min(b, clip.recordOut)
            let srcA = Double(clip.sourceIn + (from - clip.recordIn)) / Double(p.fps)
            let srcB = Double(clip.sourceIn + (to - clip.recordIn)) / Double(p.fps)
            for part in t.text(fromSource: srcA, to: srcB) {
                if let last = out.last, last.0 == part.speaker {
                    out[out.count - 1].1 += " " + part.text
                } else {
                    out.append((part.speaker, part.text))
                }
            }
        }
        return out
    }
}
