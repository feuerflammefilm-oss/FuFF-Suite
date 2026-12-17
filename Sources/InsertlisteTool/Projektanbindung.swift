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
        if let e = d.edls.first, angewendet["edl"] != d.edlKennung {
            do { try loadEDL(e) } catch { message = error.localizedDescription }
        }
        angewendet["edl"] = d.edlKennung
        if let t = d.transkript, angewendet["transkript"] != d.transkriptKennung {
            _ = try? importTranskript(t)
        }
        angewendet["transkript"] = d.transkriptKennung

        // Regel 1: Wer im Projekt als Person mit Insert-Häkchen steht, steht schon in der Liste (Timecode folgt)
        let vorhanden = Set(projekt.inserts.filter { $0.art == .person }.map { $0.zeile1.lowercased() })
        let neu = d.personen.filter { $0.listen.contains(.insert) && !$0.name.isEmpty && !vorhanden.contains($0.name.lowercased()) }
        var p = projekt
        p.inserts += neu.map { Insert(art: .person, tc: nil, zeile1: $0.name, zeile2: $0.funktion, bemerkung: "aus dem Projekt") }
        // Funktion aus der Personenliste, wo das Transkript nur den Namen kennt
        for person in d.personen where !person.funktion.isEmpty {
            for i in p.inserts.indices where p.inserts[i].art == .person && p.inserts[i].zeile2.isEmpty
                && p.inserts[i].zeile1.lowercased() == person.name.lowercased() {
                p.inserts[i].zeile2 = person.funktion
                if p.inserts[i].bemerkung == "Funktion fehlt" { p.inserts[i].bemerkung = "" }
            }
        }
        if p.inserts != projekt.inserts { projekt = p }
    }

    /// Beim Wechsel zu einem anderen Werkzeug: Änderungen in den Projektordner sichern
    func sichernImProjekt() {
        if dirty, let u = projectURL, u.deletingLastPathComponent().lastPathComponent == "Listen" { _ = saveProject(to: u) }
    }
}
