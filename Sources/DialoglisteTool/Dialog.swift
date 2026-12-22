import FuFFCore
import Foundation
import NaturalLanguage

enum BlockArt: String, Codable, CaseIterable {
    case sprecher, oton
    var label: String { self == .sprecher ? "OFF-Text" : "O-Ton" }
}

/// Ein Block der Text- und Dialogliste: zusammenhängende Rede einer Person (nicht Satz für Satz,
/// ein Bildschnitt beginnt keinen neuen Block).
struct Block: Codable, Identifiable, Hashable {
    var id: String { key }
    var key: String                 // stabil: Startsekunde + Transcribe-Sprecher der ersten Zeile
    var start: Double
    var end: Double
    var speaker: String             // Sprecher laut Transcribe
    var art: BlockArt
    var name = ""
    var funktion = ""
    var nameQuelle = ""             // woher die Person stammt
    var text: String
    var fremd = false
    var sprache = ""                // z. B. "en"
    var uebersetzung = ""
    var artQuelle = ""
    var ohneName = false            // bewusst ohne Namen (in Transcribe „ohne Insert“ o. ä.)
    /// Wer spricht: beim OFF-Text die Sprecherin / der Sprecher, beim fremdsprachigen O-Ton die Overvoice
    var stimme = ""

    var offen: [String] {
        var o: [String] = []
        if art == .oton && name.isEmpty && !ohneName { o.append("Person") }
        else if art == .oton && nameQuelle.contains("prüfen") { o.append("Person prüfen") }
        if art == .sprecher && artQuelle.contains("prüfen") { o.append("OFF-Text prüfen") }
        if fremd && uebersetzung.isEmpty { o.append("Übersetzung") }
        return o
    }
}

/// Eingaben des Nutzers, die bei jeder Neuberechnung erhalten bleiben.
struct BlockOverride: Codable, Hashable {
    var art: BlockArt?
    var name: String?
    var funktion: String?
    var text: String?
    var fremd: Bool?
    var uebersetzung: String?
    var isEmpty: Bool { art == nil && name == nil && funktion == nil && text == nil && fremd == nil && uebersetzung == nil }
}

/// Zuordnung eines Transcribe-Sprechers (gilt für alle seine Blöcke, wenn nicht einzeln geändert).
struct SpeakerSetting: Codable, Hashable {
    enum Rolle: String, Codable, CaseIterable { case auto, sprecher, person, unbekannt }
    var rolle: Rolle = .auto
    var name = ""
    var funktion = ""
    /// OFF-Text: Name der Sprecherin / des Sprechers. Person: wer die Übersetzung als Overvoice spricht.
    var stimme = ""
}

extension SpeakerSetting {
    enum CodingKeys: String, CodingKey { case rolle, name, funktion, stimme }

    /// Tolerant: ältere .fuffdialog-Dateien haben noch keine Stimme.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        rolle = try c.decodeIfPresent(Rolle.self, forKey: .rolle) ?? .auto
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? ""
        funktion = try c.decodeIfPresent(String.self, forKey: .funktion) ?? ""
        stimme = try c.decodeIfPresent(String.self, forKey: .stimme) ?? ""
    }
}

/// Dezente Hintergrundfarben für Sprecher/innen und Overvoices (feste Reihenfolge:
/// Blau, Rot, Grün, Lila, Orange, dann Türkis, Braun, Rosa) – Schrift bleibt schwarz.
enum StimmFarben {
    static let palette = ["DCE9F8", "F8DEDE", "DFF1E0", "ECE0F5", "FCE8D4", "D9F0F2", "EEE6DF", "F8DFEC"]

    /// Stimmen in der Reihenfolge ihres ersten Auftretens → Farbe (Hex ohne #).
    /// Gefärbt wird erst ab zwei Stimmen oder sobald eine Overvoice vorkommt.
    static func zuordnung(_ blocks: [Block]) -> [String: String] {
        var order: [String] = []
        var overvoice = false
        for b in blocks {
            let s = b.stimme.trimmingCharacters(in: .whitespaces)
            guard !s.isEmpty, b.art == .sprecher || b.fremd else { continue }
            if b.art == .oton { overvoice = true }
            if !order.contains(s) { order.append(s) }
        }
        guard order.count >= 2 || overvoice else { return [:] }
        return Dictionary(uniqueKeysWithValues: order.enumerated().map { ($1, palette[$0 % palette.count]) })
    }
}

struct SpeakerInfo: Identifiable, Hashable {
    var id: String { label }
    var label: String
    var seconds: Double
    var vorschlag: String           // automatisch erkannte Person (oder leer)
    var vorschlagFunktion: String
    var quelle: String
    var sprecherAnteil: Double      // Anteil auf der Sprecherspur
    var beispiel = ""               // erste Sätze, damit man die Stimme erkennt
    var ersteZeit: Double = 0
    var bloecke = 0
    var letzteZeit: Double = 0
    var offVorschlag = false        // vermutlich die OFF-Text (Sprecher/in)
    var unsicher = false            // Vorschlag nur aus der Reihenfolge – bitte prüfen
}

struct DialogInput {
    var utterances: [Utterance]
    var translation: [Utterance] = []
    var events: [EDLEvent] = []
    var rate: FrameRate = .standard
    var filmStartFrames: Int = 0
    var sprecherSpuren: Set<String> = []
    var personen: [Person] = []
    var speakerSettings: [String: SpeakerSetting] = [:]
    var overrides: [String: BlockOverride] = [:]
    var einblendungen: [Einblendung] = []
    var maxGap: Double = 0          // 0 = jeder Transkript-Absatz bleibt ein eigener Block
}

enum DialogAnalysis {
    // MARK: Namen vergleichen

    static func variants(_ s: String) -> [String] {
        let up = s.uppercased()
        let translit = up.replacingOccurrences(of: "Ä", with: "AE").replacingOccurrences(of: "Ö", with: "OE")
            .replacingOccurrences(of: "Ü", with: "UE").replacingOccurrences(of: "ß", with: "SS")
        let folded = up.folding(options: [.diacriticInsensitive], locale: Locale(identifier: "de"))
        return Array(Set([translit, folded].map { $0.unicodeScalars.filter { CharacterSet.uppercaseLetters.contains($0) }
            .map(String.init).joined() }))
    }

    static func tokens(_ s: String) -> Set<String> {
        var out: Set<String> = []
        for t in s.components(separatedBy: CharacterSet.letters.inverted) where t.count >= 3 {
            variants(t).forEach { out.insert($0) }
        }
        return out
    }

    /// Nachname(n) einer Person – bei Doppelnamen „Pany-Kucera“ zählt jeder Teil.
    static func surnameKeys(_ name: String) -> Set<String> {
        guard let last = name.split(separator: " ").last else { return [] }
        var out: Set<String> = []
        for part in last.split(separator: "-") where part.count >= 3 { variants(String(part)).forEach { out.insert($0) } }
        return out
    }

    /// Welche Person (genau eine) ist in einem Clip- oder Sprechernamen genannt?
    static func person(in text: String, _ personen: [Person]) -> Person? {
        let tk = tokens(text)
        let hits = personen.filter { !surnameKeys($0.name).isDisjoint(with: tk) }
        return Set(hits.map(\.name)).count == 1 ? hits[0] : nil     // dieselbe Person darf mehrfach in der Liste stehen
    }

    /// „Sprecher 3“, „Speaker 12“ … – von Transcribe vergeben, noch nicht benannt.
    static func isGenericSpeaker(_ s: String) -> Bool {
        s.isEmpty || s.range(of: #"^(sprecher|speaker|person|spk)\s*\d+$"#, options: [.regularExpression, .caseInsensitive]) != nil
    }

    /// In Transcribe bewusst ohne Namen: „ohne Insert“, „unbekannt“, „N.N.“ …
    static func isNoNameLabel(_ s: String) -> Bool {
        s.trimmingCharacters(in: .whitespaces).range(of: #"^(ohne\s*(insert|name|bauchbinde)|kein(e)?\s*(insert|name|bauchbinde)|unbekannt|n\.?\s?n\.?)$"#,
                                                     options: [.regularExpression, .caseInsensitive]) != nil
    }

    /// In Transcribe als OFF-Text benannt: „Sprecher“, „Sprecherin“, „Off“, „Erzähler“, „VO“ …
    static func isOffLabel(_ s: String) -> Bool {
        s.trimmingCharacters(in: .whitespaces).range(of: #"^(off[ -]?stimme|sprecher|sprecherin|sprecher/in|sprecher:in|sprecher\*in|off|off-text|offtext|off-sprecher(in)?|erzähler(in)?|kommentar|narrator|narration|voice ?over|vo)$"#,
                                                     options: [.regularExpression, .caseInsensitive]) != nil
    }

    // MARK: Zeiten

    static func overlap(_ a0: Double, _ a1: Double, _ b0: Double, _ b1: Double) -> Double {
        max(0, min(a1, b1) - max(a0, b0))
    }

    static func seconds(_ frames: Int, _ input: DialogInput) -> Double {
        Double(frames - input.filmStartFrames) / input.rate.fps
    }

    /// MM:SS (Minuten laufen über 59 weiter, z. B. 61:05)
    static func mmss(_ t: Double) -> String {
        let s = max(0, Int(t.rounded(.down)))
        return String(format: "%02d:%02d", s / 60, s % 60)
    }

    // MARK: Sprache

    static func language(_ text: String) -> (code: String, sicher: Bool, p: Double) {
        guard text.count >= 25 else { return ("de", false, 0) }
        let r = NLLanguageRecognizer()
        r.processString(text)
        guard let dom = r.dominantLanguage else { return ("de", false, 0) }
        let p = r.languageHypotheses(withMaximum: 3)[dom] ?? 0
        return (dom.rawValue, p >= 0.6, p)
    }

    // MARK: Hauptberechnung

    struct Result {
        var blocks: [Block]
        var speakers: [SpeakerInfo]
        var hinweise: [String]
    }

    static func build(_ input: DialogInput) -> Result {
        var hinweise: [String] = []
        let utts = input.utterances
        // 1) Sprecherspur: Anteil jeder Zeile, der auf einem Clip der Sprecherspur liegt
        let voIntervals: [(Double, Double)] = input.events.filter { input.sprecherSpuren.contains($0.track) }
            .map { (seconds($0.recordIn, input), seconds($0.recordOut, input)) }
        func voShare(_ u: Utterance) -> Double {
            let a = u.start, b = max(u.end, u.start + 1)
            let o = voIntervals.reduce(0.0) { $0 + overlap(a, b, $1.0, $1.1) }
            return min(1, o / (b - a))
        }
        let shares = utts.map(voShare)

        // 2) Belege für Personen: Insertliste mit Zeit (stark), Clipnamen in der EDL mit Personennamen
        var evidence: [(a: Double, b: Double, p: Person, w: Double, q: String)] = []
        for p in input.personen { if let z = p.zeit { evidence.append((z, z + 6, p, 3, "Insertliste (Zeit)")) } }
        // Bauchbinden aus dem Filmbild (stark, wie Insertliste mit Zeit) – und Schreibweise prüfen
        var schreibweise: Set<String> = []
        for e in input.einblendungen {
            guard let p = person(in: e.text, input.personen) else { continue }
            evidence.append((e.von, e.bis, p, 3, "Bauchbinde im Bild bei \(mmss(e.von))"))
            let words = e.text.split(separator: " ").count
            if words == p.name.split(separator: " ").count && Set(variants(e.text)).isDisjoint(with: variants(p.name)) {
                schreibweise.insert("Schreibweise prüfen: Bauchbinde bei \(mmss(e.von)) zeigt „\(e.text)“, Insertliste „\(p.name)“")
            }
        }
        var clipHits = 0
        for e in input.events where !input.sprecherSpuren.contains(e.track) {
            if let p = person(in: e.clipName, input.personen) {
                evidence.append((seconds(e.recordIn, input), seconds(e.recordOut, input), p, 1, "Clip „\(e.clipName)“ in der EDL"))
                clipHits += 1
            }
        }

        // 3) Je Transcribe-Sprecher: Rolle und Person
        var speakerOrder: [String] = []
        var spkSeconds: [String: Double] = [:], spkVO: [String: Double] = [:]
        var votes: [String: [String: Double]] = [:]
        var voteSource: [String: [String: String]] = [:]
        for (i, u) in utts.enumerated() {
            if spkSeconds[u.speaker] == nil { speakerOrder.append(u.speaker) }
            let d = max(1, u.end - u.start)
            spkSeconds[u.speaker, default: 0] += d
            spkVO[u.speaker, default: 0] += d * shares[i]
            if shares[i] >= 0.5 { continue }
            for ev in evidence {
                let o = overlap(u.start, max(u.end, u.start + 1), ev.a, ev.b)
                if o > 0 {
                    votes[u.speaker, default: [:]][ev.p.name, default: 0] += o * ev.w
                    voteSource[u.speaker, default: [:]][ev.p.name] = ev.q
                }
            }
        }
        let byName = Dictionary(input.personen.map { ($0.name, $0) }, uniquingKeysWith: { a, _ in a })
        var speakers: [SpeakerInfo] = []
        for s in speakerOrder {
            var info = SpeakerInfo(label: s, seconds: spkSeconds[s] ?? 0, vorschlag: "", vorschlagFunktion: "",
                                   quelle: "", sprecherAnteil: (spkVO[s] ?? 0) / max(1, spkSeconds[s] ?? 1))
            let own = utts.filter { $0.speaker == s }
            info.ersteZeit = own.first?.start ?? 0
            info.letzteZeit = own.last?.end ?? 0
            info.bloecke = own.count
            let sample = own.prefix(3).map(\.text).joined(separator: " ")
            info.beispiel = sample.count > 160 ? String(sample.prefix(160)) + " …" : sample
            if isOffLabel(s) {
                info.offVorschlag = true
                info.quelle = "in Transcribe als „\(s)“ benannt"
            } else if isNoNameLabel(s) {
                info.quelle = "in Transcribe „\(s)“ – O-Ton ohne Namen"
            } else if !isGenericSpeaker(s) {
                if let p = person(in: s, input.personen) {
                    info.vorschlag = p.name; info.vorschlagFunktion = p.funktion; info.quelle = "Name aus Transcribe + Insertliste"
                } else {
                    // „Name, Funktion“ aus Transcribe aufteilen
                    let parts = s.components(separatedBy: ",").map { $0.trimmingCharacters(in: .whitespaces) }
                    info.vorschlag = parts[0]
                    info.vorschlagFunktion = parts.dropFirst().filter { !$0.isEmpty }.joined(separator: ", ")
                    info.quelle = "Name aus Transcribe"
                }
            } else if let v = votes[s], let best = v.max(by: { $0.value < $1.value }) {
                let total = v.values.reduce(0, +)
                if best.value / total >= 0.6 {
                    info.vorschlag = best.key; info.vorschlagFunktion = byName[best.key]?.funktion ?? ""
                    info.quelle = voteSource[s]?[best.key] ?? "Insertliste"
                }
            }
            speakers.append(info)
        }

        // 3b) OFF-Text erkennen, wenn keine OFF-Text-Spur gewählt ist:
        //     spricht über den ganzen Film verteilt, oft, lange – und keine Einblendung passt zu ihr.
        let filmLen = max(1, utts.map(\.end).max() ?? 1)
        if input.sprecherSpuren.isEmpty {
            for k in speakers.indices {
                let s = speakers[k]
                guard isGenericSpeaker(s.label), s.vorschlag.isEmpty, input.speakerSettings[s.label] == nil else { continue }
                if s.bloecke >= 8 && s.seconds >= 60 && (s.letzteZeit - s.ersteZeit) >= 0.5 * filmLen {
                    speakers[k].offVorschlag = true
                    speakers[k].quelle = "vermutlich OFF-Text: spricht über den ganzen Film verteilt, ohne Einblendung"
                }
            }
        }

        // 3c) Insertliste ohne Zeiten: Reihenfolge nutzen. Personen mit Beleg in der EDL sind Fixpunkte,
        //     die übrigen bekommen der Reihe nach die nächste neue Stimme (nur Vorschlag, „prüfen“).
        if !input.personen.isEmpty && !input.personen.contains(where: { $0.zeit != nil }) {
            var anchor: [String: Double] = [:]
            for ev in evidence { anchor[ev.p.name] = min(anchor[ev.p.name] ?? .infinity, ev.a) }
            var seen = Set<String>()
            let order = input.personen.filter { seen.insert($0.name).inserted }
            let assigned = Set(speakers.map(\.vorschlag).filter { !$0.isEmpty })
            var used = Set<String>()
            var lower = 0.0
            for (n, p) in order.enumerated() {
                if let a = anchor[p.name] { lower = max(lower, a); continue }
                if assigned.contains(p.name) { continue }
                let upper = order[(n + 1)...].compactMap { anchor[$0.name] }.first ?? .infinity
                if let k = speakers.indices.first(where: { k in
                    let s = speakers[k]
                    return isGenericSpeaker(s.label) && s.vorschlag.isEmpty && !s.offVorschlag && !used.contains(s.label)
                        && input.speakerSettings[s.label] == nil && s.seconds >= 15
                        && s.ersteZeit >= lower - 5 && s.ersteZeit < upper
                }) {
                    speakers[k].vorschlag = p.name; speakers[k].vorschlagFunktion = p.funktion
                    speakers[k].quelle = "Reihenfolge der Insertliste – bitte prüfen"; speakers[k].unsicher = true
                    used.insert(speakers[k].label)
                    lower = speakers[k].ersteZeit
                }
            }
        }
        let infoBy = Dictionary(speakers.map { ($0.label, $0) }, uniquingKeysWith: { a, _ in a })

        // 4) Blöcke bilden: gleiche Person, gleiche Art, Lücke ≤ maxGap
        func artFor(_ i: Int) -> (BlockArt, String) {
            let set = input.speakerSettings[utts[i].speaker]
            let spk = utts[i].speaker
            if set?.rolle == .sprecher { return (.sprecher, "Stimme „\(spk)“ als OFF-Text zugeordnet") }
            if set?.rolle == .person || set?.rolle == .unbekannt { return (.oton, "Stimme „\(spk)“ als Person zugeordnet") }
            if isOffLabel(spk) { return (.sprecher, "in Transcribe als „\(spk)“ benannt") }
            if let info = infoBy[spk], !info.vorschlag.isEmpty, !info.unsicher {
                return (.oton, "Stimme gehört zu \(info.vorschlag) (\(info.quelle))")      // erkannte Person ist nie OFF-Text
            }
            if input.sprecherSpuren.isEmpty {
                if infoBy[spk]?.offVorschlag == true { return (.sprecher, infoBy[spk]!.quelle + " – bitte prüfen") }
                return (.oton, "keine OFF-Text-Spur gewählt")
            }
            // Ganze Stimme entscheidet, wenn eindeutig; sonst die einzelne Zeile
            let share = (spkVO[spk] ?? 0) / max(1, spkSeconds[spk] ?? 1)
            if share >= 0.6 { return (.sprecher, "Stimme liegt zu \(Int(share * 100)) % auf der OFF-Text-Spur") }
            if share <= 0.2 { return (.oton, "Stimme liegt nur zu \(Int(share * 100)) % auf der OFF-Text-Spur") }
            return shares[i] >= 0.5 ? (.sprecher, "liegt auf der OFF-Text-Spur") : (.oton, "nicht auf der OFF-Text-Spur")
        }
        var blocks: [Block] = []
        for i in utts.indices {
            let u = utts[i]
            let (art, aq) = artFor(i)
            let continues = blocks.last.map { l in
                let t = l.text.trimmingCharacters(in: .whitespacesAndNewlines)
                return !(t.hasSuffix(".") || t.hasSuffix("!") || t.hasSuffix("?") || t.hasSuffix("…")
                         || t.hasSuffix(".\"") || t.hasSuffix("“") || t.hasSuffix("\"")) } ?? false
            // Jeder Absatz des Transkripts ist ein eigener Block – geteilt wird in der Transkription, auch mitten
            // im Satz. Zusammengefügt wird nur ausdrücklich (maxGap > 0), nie von selbst.
            if input.maxGap > 0, var last = blocks.last, last.speaker == u.speaker, last.art == art, u.start - last.end <= input.maxGap, continues,
               input.overrides["\(Int(u.start))|\(u.speaker)"] == nil {
                last.text += " " + u.text
                last.end = max(last.end, u.end)
                blocks[blocks.count - 1] = last
            } else {
                blocks.append(Block(key: "\(Int(u.start))|\(u.speaker)", start: u.start, end: u.end, speaker: u.speaker,
                                    art: art, text: u.text, artQuelle: aq))
            }
        }

        // 5) Person, Sprache, Übersetzung je Block; danach Nutzereingaben
        for i in blocks.indices {
            var b = blocks[i]
            let set = input.speakerSettings[b.speaker] ?? SpeakerSetting()
            if b.art == .oton && isNoNameLabel(b.speaker) && set.rolle == .auto { b.ohneName = true; b.nameQuelle = "in Transcribe „\(b.speaker)“" }
            if b.art == .oton && !b.ohneName {
                // Beleg direkt im Block (Einblendung während der Rede) geht vor
                var direct: [String: Double] = [:]
                var dq: [String: String] = [:]
                for ev in evidence {
                    let o = overlap(b.start, max(b.end, b.start + 1), ev.a, ev.b)
                    if o > 0 { direct[ev.p.name, default: 0] += o * ev.w; dq[ev.p.name] = ev.q }
                }
                if set.rolle == .person, !set.name.isEmpty {
                    b.name = set.name; b.funktion = set.funktion; b.nameQuelle = "Zuordnung Sprecher „\(b.speaker)“"
                } else if set.rolle == .unbekannt {
                    b.nameQuelle = "als unbekannt markiert"
                } else if let info = infoBy[b.speaker], !info.vorschlag.isEmpty, !info.unsicher {
                    // Stimme eindeutig (in Transcribe benannt oder mehrheitlich belegt) – gilt für alle ihre Blöcke
                    b.name = info.vorschlag; b.funktion = info.vorschlagFunktion
                    b.nameQuelle = isGenericSpeaker(b.speaker) ? "gleiche Stimme laut Transcribe (\(info.quelle))" : info.quelle
                } else if direct.count == 1, let n = direct.keys.first, let p = byName[n] {
                    b.name = p.name; b.funktion = p.funktion; b.nameQuelle = dq[n] ?? ""
                } else if let info = infoBy[b.speaker], !info.vorschlag.isEmpty {
                    b.name = info.vorschlag; b.funktion = info.vorschlagFunktion
                    b.nameQuelle = "gleiche Stimme laut Transcribe (\(info.quelle))"
                }
            }
            let lang = language(b.text)
            if lang.sicher && lang.code != "de" {
                b.fremd = true; b.sprache = lang.code
                let tr = input.translation.filter { overlap($0.start, max($0.end, $0.start + 1), b.start, max(b.end, b.start + 1)) > 0 }
                b.uebersetzung = tr.map(\.text).joined(separator: " ")
            }
            if let o = input.overrides[b.key] {
                if let v = o.art { b.art = v; b.artQuelle = "Nutzer" }
                if let v = o.name { b.name = v; b.nameQuelle = "Nutzer"; if !v.isEmpty { b.ohneName = false } }
                if let v = o.funktion { b.funktion = v }
                if let v = o.text { b.text = v }
                if let v = o.fremd { b.fremd = v }
                if let v = o.uebersetzung { b.uebersetzung = v }
            }
            if b.art == .sprecher { b.name = ""; b.funktion = ""; b.nameQuelle = "" }
            // Sprecher/in bzw. Overvoice aus der Zuordnung der Stimme
            b.stimme = (b.art == .sprecher || b.fremd) ? set.stimme.trimmingCharacters(in: .whitespaces) : ""
            blocks[i] = b
        }
        if !input.personen.isEmpty && clipHits == 0 && !input.events.isEmpty && !input.personen.contains(where: { $0.zeit != nil }) {
            hinweise.append("In der EDL kommt kein Clip mit einem Namen aus der Insertliste vor – Personen bitte in „Sprecher zuordnen“ wählen.")
        }
        hinweise += schreibweise.sorted()
        let offCount = blocks.filter { $0.art == .sprecher }.count
        if offCount == 0 {
            hinweise.append("Noch kein OFF-Text: in „Personen zuordnen“ die Stimme des OFF-Texts markieren.")
        } else if offCount * 10 > blocks.count * 7 {
            hinweise.append("Fast alles ist OFF-Text – ist bei „Dateien & Spuren“ eine O-Ton-Spur als OFF-Text-Spur angehakt?")
        }
        return Result(blocks: blocks, speakers: speakers, hinweise: hinweise)
    }

    /// Spuren, deren Clipnamen nach Sprecher/Off klingen, vorschlagen.
    static func suggestedVOTracks(_ events: [EDLEvent]) -> Set<String> {
        var hits: [String: Int] = [:]
        let re = try! NSRegularExpression(pattern: #"(?<![A-Z])(VO|OFF|SPRECHER|SPRECHERIN|SCRATCH|NARRATION|KOMMENTAR|VOICEOVER)(?![A-Z])"#,
                                          options: [.caseInsensitive])
        for e in events where !e.track.hasSuffix("V") {
            let ns = e.clipName as NSString
            if re.firstMatch(in: e.clipName, range: NSRange(location: 0, length: ns.length)) != nil { hits[e.track, default: 0] += 1 }
        }
        return Set(hits.filter { $0.value >= 2 }.keys)
    }
}
