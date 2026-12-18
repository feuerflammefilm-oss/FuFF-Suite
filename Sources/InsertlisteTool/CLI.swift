import FuFFCore
import Foundation

/// Kommandozeilenmodus für den automatischen Test beim Bauen:
/// Insertliste --cli [--projekt x.fuffinsert] [--produktion p.fuffprod] [--edl a.edl] [--transkript t.csv]
///             [--filmstart 10:00:00:00] [--rate 25]
///             [--person "TC|Name|Funktion"] [--titel "TC|Titel|Untertitel"] [--ort "TC|Ort|Zusatz"]
///             [--speichern x.fuffinsert] --out liste.docx
enum CLI {
    /// - args: wie `CommandLine.arguments` (Element 0 = Programmname)
    static func runIfRequested(_ args: [String] = CommandLine.arguments) -> Bool {
        guard args.contains("--cli") else { return false }
        setvbuf(stdout, nil, _IONBF, 0)
        var p = InsertProjekt()
        var out: URL?, saveTo: URL?
        var i = 1
        func next() -> String? { i += 1; return i < args.count ? args[i] : nil }
        func eintrag(_ art: InsertArt, _ v: String) {
            let f = v.components(separatedBy: "|")
            p.inserts.append(Insert(art: art, tc: f.first.flatMap { p.parseTC($0) },
                                    zeile1: f.count > 1 ? f[1] : "", zeile2: f.count > 2 ? f[2] : "",
                                    bemerkung: f.count > 3 ? f[3] : ""))
        }
        do {
            while i < args.count {
                switch args[i] {
                case "--projekt": if let v = next() { p = try InsertProjekt.load(from: URL(fileURLWithPath: v)) }
                case "--produktion": if let v = next() { p.produktion = try Produktionsdaten.load(from: URL(fileURLWithPath: v)) }
                case "--rate": if let v = next(), let r = FrameRate.byLabel(v) { p.bildrate = r.label }
                case "--filmstart": if let v = next(), let f = TCFormat.parse(v, rate: p.rate) { p.filmStartTC = TCFormat.string(f, rate: p.rate) }
                case "--edl":
                    if let v = next() {
                        let u = URL(fileURLWithPath: v)
                        let f = try EDLParser.parse(u, rate: p.rate)
                        if let first = f.events.map(\.recordIn).min(), let last = f.events.map(\.recordOut).max() {
                            let hour = 3600 * p.rate.nominal
                            let full = (first / hour) * hour
                            let start = first - full <= 120 * p.rate.nominal ? full : first
                            p.filmStartTC = TCFormat.string(start, rate: p.rate)
                            p.laengeSekunden = Double(last - start) / p.rate.fps
                            p.edlPfad = u.path
                        }
                    }
                case "--transkript":
                    if let v = next() {
                        for g in TranskriptPersonen.personen(try TranscriptCSV.parse(URL(fileURLWithPath: v))) {
                            p.inserts.append(Insert(art: .person, tc: p.startFrames + Int((g.zeit * p.rate.fps).rounded()),
                                                    zeile1: g.name, zeile2: g.funktion))
                        }
                    }
                case "--person": if let v = next() { eintrag(.person, v) }
                case "--titel": if let v = next() { eintrag(.titel, v) }
                case "--ort": if let v = next() { eintrag(.ort, v) }
                case "--credit": if let v = next() { eintrag(.credit, v) }
                case "--abspann": if let v = next() { p.abspann += (p.abspann.isEmpty ? "" : "\n") + v }
                case "--abspann-tc": if let v = next() { p.abspannTC = p.parseTC(v) }
                case "--rueckmeldung":
                    if let v = next() {
                        let b = try p.rueckmeldung(lines: DocxReader.lines(URL(fileURLWithPath: v)))
                        print("Rückmeldung: \(b.text)")
                    }
                case "--bauchbinden":
                    // Abgleich mit Bauchbinden in einer EDL (Clipnamen wie „BB HUBER“): Zeiten übernehmen
                    if let v = next() {
                        let clips = BauchbindenAbgleich.clips([URL(fileURLWithPath: v)], rate: p.rate, spurbelegung: [:])
                        print("Abgleich: " + BauchbindenAbgleich.abgleichen(&p, clips: clips).text.replacingOccurrences(of: "\n", with: " | "))
                    }
                case "--out": if let v = next() { out = URL(fileURLWithPath: v) }
                case "--speichern": if let v = next() { saveTo = URL(fileURLWithPath: v) }
                default: break
                }
                i += 1
            }
            print("Filmbeginn \(p.filmStartTC) · \(p.bildrate) fps · \(p.inserts.count) Einträge")
            for e in p.sortiert {
                print("\(p.tcString(e.tc))\t\(e.art.label)\t\(e.zeile1)\t\(e.zeile2)\t\(e.bemerkung)"
                      + (e.aenderung.isEmpty ? "" : "\t[\(e.aenderung)]"))
            }
            if !p.abspann.isEmpty {
                print("Abspann ab \(p.tcString(p.abspannTC)):\n\(p.abspann)")
                if !p.abspannAenderung.isEmpty { print("[Abspann geändert]") }
            }
            if let saveTo { try p.save(to: saveTo); print("Gesichert: \(saveTo.lastPathComponent)") }
            guard let out else {
                FileHandle.standardError.write(Data("Aufruf: --cli [--projekt X.fuffinsert] [--person \"TC|Name|Funktion\"] --out LISTE.docx\n".utf8))
                exit(2)
            }
            try DocxExport.write(p, to: out)
            print("OK \(p.inserts.count) Einträge → \(out.path)")
            exit(0)
        } catch {
            FileHandle.standardError.write(Data("FEHLER: \(error.localizedDescription)\n".utf8))
            exit(1)
        }
    }
}
