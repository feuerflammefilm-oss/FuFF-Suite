import FuFFCore
import Foundation

/// Kommandozeilenmodus für den automatischen Test beim Bauen:
/// Dialogliste --cli --transkript t.csv [--uebersetzung u.csv] [--edl a.edl] [--insertliste i.docx]
///             [--sprecherspur A3] [--filmstart 10:00:00:00] [--rate 25] [--produktion p.fuffprod]
///             [--person "Sprecher 2=Name"] [--speichern x.fuffdialog] [--projekt x.fuffdialog] --out liste.docx
enum CLI {
    /// - args: wie `CommandLine.arguments` (Element 0 = Programmname)
    static func runIfRequested(_ args: [String] = CommandLine.arguments) -> Bool {
        guard args.contains("--cli") else { return false }
        setvbuf(stdout, nil, _IONBF, 0)
        var s = DialogSession()
        var out: URL?, saveTo: URL?
        var files: [URL] = []
        var spuren: [String] = []
        var i = 1
        func next() -> String? { i += 1; return i < args.count ? args[i] : nil }
        do {
            while i < args.count {
                switch args[i] {
                case "--projekt": if let v = next() { s = try DialogSession.load(from: URL(fileURLWithPath: v)) }
                case "--transkript", "--edl", "--insertliste", "--produktion":
                    if let v = next() { files.append(URL(fileURLWithPath: v)) }
                case "--uebersetzung":
                    if let v = next() {
                        let u = URL(fileURLWithPath: v)
                        s.uebersetzung = .init(name: u.lastPathComponent, pfad: u.path, inhalt: try EDLParser.readText(u))
                    }
                case "--film": if let v = next() { files.append(URL(fileURLWithPath: v)) }
                case "--sprecherspur": if let v = next() { spuren.append(v) }
                case "--keine-spur": spuren = ["-"]
                case "--offtext":
                    // „Sprecher 1“ oder „Sprecher 1=Anna Muster“ (mit Namen der Sprecherin)
                    if let v = next() {
                        let p = v.split(separator: "=", maxSplits: 1).map(String.init)
                        s.sprecherZuordnung[p[0]] = SpeakerSetting(rolle: .sprecher, stimme: p.count > 1 ? p[1] : "")
                    }
                case "--overvoice":
                    // „Sprecher 3=Max Muster“: Übersetzung dieser Stimme spricht Max Muster
                    if let v = next(), let eq = v.firstIndex(of: "=") {
                        let label = String(v[..<eq])
                        var set = s.sprecherZuordnung[label] ?? SpeakerSetting()
                        set.stimme = String(v[v.index(after: eq)...])
                        s.sprecherZuordnung[label] = set
                    }
                case "--filmstart": if let v = next() { s.filmStartTC = v }
                case "--rate": if let v = next(), let r = FrameRate.byLabel(v) { s.bildrate = r.label }
                case "--person":
                    if let v = next(), let eq = v.firstIndex(of: "=") {
                        s.sprecherZuordnung[String(v[..<eq])] = SpeakerSetting(rolle: .person, name: String(v[v.index(after: eq)...]))
                    }
                case "--out": if let v = next() { out = URL(fileURLWithPath: v) }
                case "--speichern": if let v = next() { saveTo = URL(fileURLWithPath: v) }
                default: break
                }
                i += 1
            }
            for f in files {
                let r = try s.add(f)
                print("Geladen: \(f.lastPathComponent) (\(r))")
            }
            if !spuren.isEmpty { s.sprecherSpuren = spuren.filter { $0 != "-" } }
            if !s.filmPfad.isEmpty && s.einblendungen.isEmpty {
                s.einblendungen = try FilmScanner.scanSync(URL(fileURLWithPath: s.filmPfad))
                print("Im Bild gelesen: \(s.einblendungen.count) Textzeilen")
                for e in s.einblendungen.prefix(30) { print("  \(DialogAnalysis.mmss(e.von))–\(DialogAnalysis.mmss(e.bis))  \(e.text)") }
            }
            let p = s.parsed()
            p.warnungen.forEach { print("Hinweis: \($0)") }
            let res = DialogAnalysis.build(s.input(p))
            res.hinweise.forEach { print("Hinweis: \($0)") }
            print("Filmbeginn \(DialogSession.tcString(p.filmStartFrames, rate: s.rate)) · Sprecherspur \(s.sprecherSpuren.joined(separator: ",")) · \(p.personen.count) Personen")
            for sp in res.speakers {
                print("  \(sp.label): \(sp.vorschlag.isEmpty ? "?" : sp.vorschlag) [\(sp.quelle)] Sprecherspur \(Int(sp.sprecherAnteil * 100)) %")
            }
            for b in res.blocks {
                let who = b.art == .sprecher ? "SPRECHER" : (b.name.isEmpty ? "?" : "\(b.name) (\(b.funktion))")
                let l = DialogAnalysis.language(b.text)
                print("\(DialogAnalysis.mmss(b.start))\t\(who)\t\(l.code) \(Int(l.p * 100)) %\t\(b.fremd ? "[\(b.sprache)] " : "")\(b.text.prefix(60))")
            }
            if let saveTo { try s.save(to: saveTo); print("Gesichert: \(saveTo.lastPathComponent)") }
            guard let out else {
                FileHandle.standardError.write(Data("Aufruf: --cli --transkript T.csv [--edl E.edl] [--insertliste I.docx] --out LISTE.docx\n".utf8))
                exit(2)
            }
            try DocxExport.write(blocks: res.blocks, produktion: s.produktion, laenge: p.laenge, to: out)
            print("OK \(res.blocks.count) Blöcke → \(out.path)")
            exit(0)
        } catch {
            FileHandle.standardError.write(Data("FEHLER: \(error.localizedDescription)\n".utf8))
            exit(1)
        }
    }
}
