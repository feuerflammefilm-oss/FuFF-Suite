import FuFFCore
import Foundation

/// Insertliste im Projekt der Suite: Film, EDL, Transkript, Kopfdaten und Personen (Insert ✓) kommen aus dem
/// Projekt; die Liste selbst liegt im Projektordner unter Listen/Insertliste.fuffinsert.
extension AppModel {
    func verbinde(_ d: ProjektDaten?) {
        guard let d else { return }
        let datei = d.listenDatei("Insertliste", endung: InsertProjekt.fileExtension)

        // Anderes Projekt: die Liste dieses Projekts öffnen (oder leer beginnen)
        if projectURL?.standardizedFileURL != datei.standardizedFileURL {
            if dirty, let alt = projectURL { _ = saveProject(to: alt) }
            if FileManager.default.fileExists(atPath: datei.path) { openProject(datei) } else { closeAll(); projectURL = datei }
            angewendet = [:]
            namenStand = Dictionary(projekt.inserts.filter { $0.art == .person }.map { ($0.id, $0.zeile1) }, uniquingKeysWith: { a, _ in a })
        }

        // Kopfdaten: immer die des Projekts
        if produktion != d.produktion {
            var p = d.produktion
            p.filmPfad = projekt.produktion.filmPfad
            p.edlPfad = projekt.produktion.edlPfad
            produktion = p
        }
        if let f = d.film, angewendet["film"] != d.filmKennung, projekt.filmPfad != f.path || !hasFilm {
            loadFilm(f)
        }
        angewendet["film"] = d.filmKennung
        let neueFassung = angewendet["edl"] != d.edlKennung
        if let e = d.edls.first, neueFassung {
            do { try loadEDL(e) } catch { message = error.localizedDescription }
        }
        angewendet["edl"] = d.edlKennung
        // Team-Personen (Sprecherin, Kamera …) und Personen ohne Insert-Häkchen gehören nicht in die Insertliste
        nichtInsert = Set(d.personen.filter { $0.rolle == .team || !$0.listen.contains(.insert) }.map { $0.name.lowercased() })
        projektNamen = Set(d.personen.map { $0.name.lowercased() })
        let auswahl = d.personen.filter { !$0.name.isEmpty && $0.rolle == .protagonist }.map { (name: $0.name, funktion: $0.funktion) }
        if auswahl.map(\.name) != projektPersonen.map(\.name) || auswahl.map(\.funktion) != projektPersonen.map(\.funktion) {
            projektPersonen = auswahl
        }
        if let t = d.transkript, angewendet["transkript"] != d.transkriptKennung {
            _ = try? importTranskript(t)
        }
        angewendet["transkript"] = d.transkriptKennung

        // Regel 1: Wer im Projekt als Person mit Insert-Häkchen steht, steht schon in der Liste (Timecode folgt)
        let vorhanden = Set(projekt.inserts.filter { $0.art == .person }.map { $0.zeile1.lowercased() })
        let neu = d.personen.filter { $0.listen.contains(.insert) && !$0.name.isEmpty && !vorhanden.contains($0.name.lowercased()) }
        var p = projekt
        // Umbenannte Personen (im Projekt, in der Transkription …): alte Namen in der Liste ersetzen
        if !d.umbenennungen.isEmpty, angewendet["umbenennung"] != d.umbenennungKennung {
            for i in p.inserts.indices where p.inserts[i].art == .person {
                let n = Umbenennung.name(p.inserts[i].zeile1, d.umbenennungen)
                if n != p.inserts[i].zeile1 { p.inserts[i].zeile1 = n; namenStand[p.inserts[i].id] = n }
            }
        }
        angewendet["umbenennung"] = d.umbenennungKennung
        // Team-Personen (z. B. die Sprecherin) gehören in den Abspann, nicht in die Insertliste
        let team = Set(d.personen.filter { $0.rolle == .team }.map { $0.name.lowercased() })
        p.inserts.removeAll { $0.art == .person && team.contains($0.zeile1.lowercased()) }
        p.inserts += neu.map { Insert(art: .person, tc: nil, zeile1: $0.name, zeile2: $0.funktion, bemerkung: "aus dem Projekt") }
        // Funktion aus der Personenliste, wo das Transkript nur den Namen kennt
        for person in d.personen where !person.funktion.isEmpty {
            for i in p.inserts.indices where p.inserts[i].art == .person && p.inserts[i].zeile2.isEmpty
                && p.inserts[i].zeile1.lowercased() == person.name.lowercased() {
                p.inserts[i].zeile2 = person.funktion
                if p.inserts[i].bemerkung == "Funktion fehlt" { p.inserts[i].bemerkung = "" }
            }
        }
        // Abspann aus dem Team des Projekts (Häkchen „Abspann“): je Funktion eine Zeile „Kamera: Kim Beispiel, Alex Test“.
        // Solange niemand den Abspann von Hand geändert hat, folgt er der Personenliste.
        var funktionen: [String] = []
        var namen: [String: [String]] = [:]
        for person in d.personen where person.rolle == .team && person.listen.contains(.abspann) && !person.name.isEmpty {
            let f = person.funktion.isEmpty ? "Mitarbeit" : person.funktion
            if namen[f] == nil { funktionen.append(f) }
            namen[f, default: []].append(person.name)
        }
        let abspann = funktionen.map { "\($0): \(namen[$0]!.joined(separator: ", "))" }.joined(separator: "\n")
        let bisher = p.abspann.trimmingCharacters(in: .whitespacesAndNewlines)
        if !abspann.isEmpty, bisher.isEmpty || bisher == angewendet["abspann"], p.abspann != abspann { p.abspann = abspann }
        if !abspann.isEmpty { angewendet["abspann"] = abspann }
        // Neue Fassung: Zeiten der Einträge an die Bauchbinden-Spur der EDL anpassen
        if neueFassung, !d.edls.isEmpty {
            let clips = BauchbindenAbgleich.clips(d.edls, rate: d.bildrate, spurbelegung: d.spurbelegung)
            let r = BauchbindenAbgleich.abgleichen(&p, clips: clips)
            if !r.leer { message = "Abgleich mit der Fassung „\(d.fassung ?? "")“:\n" + r.text }
        }
        if p.inserts != projekt.inserts || p.abspann != projekt.abspann { projekt = p }
    }

    /// Personen, die in der Insertliste angelegt wurden und im Projekt noch fehlen (Name, Funktion)
    func neuePersonen() -> [(name: String, funktion: String)] {
        var gesehen = Set<String>()
        return projekt.inserts.filter { $0.art == .person }.compactMap { e in
            let n = e.zeile1.trimmingCharacters(in: .whitespaces)
            guard !n.isEmpty, !projektNamen.contains(n.lowercased()), gesehen.insert(n.lowercased()).inserted else { return nil }
            return (n, e.zeile2.trimmingCharacters(in: .whitespaces))
        }
    }

    /// Personen-Einträge, die seit dem letzten Abgleich einen anderen Namen bekommen haben
    func namensAenderungen() -> [Umbenennung] {
        var out: [Umbenennung] = []
        var stand: [UUID: String] = [:]
        for e in projekt.inserts where e.art == .person {
            let n = e.zeile1.trimmingCharacters(in: .whitespaces)
            if let alt = namenStand[e.id], !alt.isEmpty, !n.isEmpty, alt != n { out.append(Umbenennung(alt: alt, neu: n)) }
            stand[e.id] = n
        }
        namenStand = stand
        return out
    }

    /// Beim Wechsel zu einem anderen Werkzeug: Änderungen in den Projektordner sichern
    func sichernImProjekt() {
        if dirty, let u = projectURL, u.deletingLastPathComponent().lastPathComponent == "Listen" { _ = saveProject(to: u) }
    }
}
