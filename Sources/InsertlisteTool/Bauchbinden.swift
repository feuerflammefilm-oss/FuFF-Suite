import FuFFCore
import Foundation

/// Abgleich der Insertliste mit der Bauchbinden-Spur der EDL: Wo eine Bauchbinde zu einem Eintrag passt
/// (Name im Clipnamen, z. B. „BB HUBER“ ↔ „Anna Huber“), übernimmt der Eintrag deren Zeit. So folgen die
/// Insert-Zeiten jeder neuen Fassung. Bauchbinden ohne Eintrag und Einträge ohne Bauchbinde werden gemeldet.
enum BauchbindenAbgleich {
    struct Clip { var name: String; var tc: Int }

    struct Ergebnis {
        var aktualisiert: [String] = []
        var ohneEintrag: [String] = []
        var ohneBauchbinde: [String] = []
        var leer: Bool { aktualisiert.isEmpty && ohneEintrag.isEmpty && ohneBauchbinde.isEmpty }

        var text: String {
            var t: [String] = []
            if !aktualisiert.isEmpty { t.append("\(aktualisiert.count) Zeit(en) aus der Bauchbinden-Spur übernommen: " + aktualisiert.joined(separator: ", ")) }
            if !ohneEintrag.isEmpty { t.append("Bauchbinden ohne Eintrag in der Liste: " + ohneEintrag.joined(separator: ", ")) }
            if !ohneBauchbinde.isEmpty { t.append("Einträge ohne Bauchbinde in der EDL: " + ohneBauchbinde.joined(separator: ", ")) }
            return t.joined(separator: "\n")
        }
    }

    /// Clipname, der nach Bauchbinde aussieht (für EDLs, deren Grafiken auf derselben Spur liegen wie das Bild)
    static func istBauchbinde(_ name: String) -> Bool {
        let n = name.uppercased()
        return n.hasPrefix("BB ") || n.hasPrefix("BB_") || n.contains("BAUCHBINDE") || n.hasPrefix("INSERT")
    }

    /// Bauchbinden aus den EDLs: Bildereignisse auf Spuren, die im Projekt als „Inserts“ belegt sind,
    /// und Clips, deren Name nach Bauchbinde aussieht. Zeit = Record-In (Band-Timecode in Frames).
    static func clips(_ edls: [URL], rate: FrameRate, spurbelegung: [String: SpurKategorie]) -> [Clip] {
        let mehrere = edls.count > 1
        var out: [Clip] = []
        for u in edls {
            let prefix = mehrere ? u.deletingPathExtension().lastPathComponent + " · " : ""
            guard let f = try? EDLParser.parse(u, rate: rate, trackPrefix: prefix) else { continue }
            for e in f.events where e.track.hasSuffix("V") {
                let name = e.clipName.isEmpty ? e.reel : e.clipName
                if spurbelegung[e.track] == .inserts || istBauchbinde(name) { out.append(Clip(name: name, tc: e.recordIn)) }
            }
        }
        // Blenden erzeugen zwei Ereignisse desselben Clips – jede Bauchbinde nur einmal
        var gesehen = Set<String>()
        return out.sorted { $0.tc < $1.tc }.filter { gesehen.insert("\($0.name)|\($0.tc)").inserted }
    }

    static func woerter(_ s: String) -> Set<String> {
        let leer: Set<String> = ["bb", "bauchbinde", "insert", "psd", "png", "tif", "tiff", "mov", "mxf", "new", "neu", "final"]
        return Set(s.lowercased().folding(options: .diacriticInsensitive, locale: Locale(identifier: "de_AT"))
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { $0.count >= 3 && !leer.contains($0) && Int($0) == nil })
    }

    /// Passt der Clip zu einem Eintrag? Alle Wörter des Namens im Clipnamen – oder der Nachname.
    static func passt(_ clip: String, _ eintrag: Insert) -> Bool {
        let c = woerter(clip)
        let w = woerter(eintrag.zeile1)
        guard !c.isEmpty, !w.isEmpty else { return false }
        if w.isSubset(of: c) { return true }
        if eintrag.art == .person, let nachname = eintrag.zeile1.split(separator: " ").last.map(String.init),
           let n = woerter(nachname).first, c.contains(n) { return true }
        return false
    }

    static func abgleichen(_ p: inout InsertProjekt, clips: [Clip]) -> Ergebnis {
        var r = Ergebnis()
        guard !clips.isEmpty else { return r }
        var benutzt = Set<UUID>()
        // Einträge in ihrer bisherigen Reihenfolge – bei mehreren Auftritten derselben Person der Reihe nach
        let reihenfolge = p.sortiert.map(\.id)
        for clip in clips {
            guard let id = reihenfolge.first(where: { id in
                !benutzt.contains(id) && p.inserts.first(where: { $0.id == id }).map { $0.art != .credit && passt(clip.name, $0) } == true
            }), let i = p.inserts.firstIndex(where: { $0.id == id }) else {
                r.ohneEintrag.append("\(clip.name) (\(p.tcString(clip.tc)))")
                continue
            }
            benutzt.insert(id)
            if p.inserts[i].tc != clip.tc {
                p.inserts[i].tc = clip.tc
                r.aktualisiert.append("\(p.inserts[i].zeile1) → \(p.tcString(clip.tc))")
            }
        }
        r.ohneBauchbinde = p.inserts.filter { $0.art == .person && !benutzt.contains($0.id) && !$0.zeile1.isEmpty }.map(\.zeile1)
        return r
    }
}
