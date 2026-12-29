import FuFFCore
import Foundation

/// Schnittliste im Projekt der Suite: Film, EDL der aktuellen Fassung, Kopfdaten und Spurbelegung kommen aus dem
/// Projekt; die Liste selbst liegt unter Listen/Schnittliste.schnittliste.
extension ProjectStore {
    func verbinde(_ d: ProjektDaten?) {
        guard let d else { return }
        let datei = d.listenDatei("Schnittliste", endung: Self.fileExtension)

        if fileURL?.standardizedFileURL != datei.standardizedFileURL {
            if dirty, fileURL != nil { _ = save() }
            if FileManager.default.fileExists(atPath: datei.path) {
                open(datei)
            } else {
                player.unload()
                project = Project()
                fileURL = datei
                dirty = false
            }
            lastSession = nil
            angewendet = [:]
        }

        // Kopfdaten aus dem Projekt (Titel, Produktionsnummer, Regie …)
        if let json = try? JSONEncoder().encode(d.produktion) {
            let kennung = json.base64EncodedString()
            if angewendet["produktion"] != kennung {
                _ = try? project.header.importProduction(json)
                angewendet["produktion"] = kennung
            }
        }
        if project.sources.isEmpty { project.fps = d.bildrate.nominal }
        projektPersonen = d.personen.map(\.name).filter { !$0.isEmpty }
        projektProtagonisten = d.personen.filter { $0.rolle == .protagonist }.map(\.name).filter { !$0.isEmpty }
        // Umbenannte Personen: alte Namen in den Beschreibungen ersetzen
        if !d.umbenennungen.isEmpty, angewendet["umbenennung"] != d.umbenennungKennung {
            var p = project
            for i in p.rows.indices {
                if let m = p.rows[i].motiv { p.rows[i].motiv = Umbenennung.text(m, d.umbenennungen) }
            }
            p.glossary = p.glossary.map { Umbenennung.name($0, d.umbenennungen) }
            if p.rows != project.rows || p.glossary != project.glossary { project = p }
        }
        angewendet["umbenennung"] = d.umbenennungKennung
        // Sprechernamen aus der Transkription (für „OT“ und den gesprochenen Text) immer frisch lesen
        transkriptOrdner = d.ordner.appendingPathComponent("Transkript")
        reloadTranscripts()

        if let f = d.film, project.filmPath != f.path || player.url == nil, angewendet["film"] != d.filmKennung {
            loadFilm(f)
        }
        angewendet["film"] = d.filmKennung

        // EDL der aktuellen Fassung: Schnitte zum Springen; Zeilen erst auf Wunsch („Zeilen aus der EDL bilden“)
        if angewendet["edl"] != d.edlKennung {
            angewendet["edl"] = d.edlKennung
            projektEDLs = d.edls
            let mehrere = d.edls.count > 1
            var spuren: [URL: Int] = [:]
            var schnitte = Set<Int>()
            for u in d.edls {
                let prefix = mehrere ? u.deletingPathExtension().lastPathComponent + " · " : ""
                switch d.spurbelegung[prefix + "V"] {
                case .eigendreh: spuren[u] = 1
                case .orfArchiv: spuren[u] = 2
                case .stock: spuren[u] = 3
                default: spuren[u] = 0
                }
                if let f = try? EDLParser.parse(u, rate: d.bildrate, trackPrefix: prefix) {
                    for e in f.events where e.track.hasSuffix("V") && d.spurbelegung[e.track] != .ignorieren {
                        schnitte.insert(e.recordIn)
                        schnitte.insert(e.recordOut)
                    }
                }
            }
            projektSpuren = spuren
            projektSchnitte = schnitte.sorted()
            // Film ohne eigene Timecode-Spur zählte ab 0: an den Beginn der Sequenz legen, sonst passen die Schnitte nicht
            if project.sources.isEmpty, project.filmStart == 0, project.filmPath != nil,
               let start = Self.sequenzStart(projektSchnitte, fps: project.fps), start > 0 {
                // schon mitgeschriebene Zeilen bleiben an derselben Filmstelle
                var p = project
                for i in p.rows.indices { p.rows[i].start += start; p.rows[i].end += start }
                p.filmStart = start
                p.recordStart = start
                project = p
            }
        }
        exportZiel = { d.exportZiel(liste: "Schnittliste", endung: "xlsx") }
    }

    func sichernImProjekt() {
        if dirty, let u = fileURL, u.deletingLastPathComponent().lastPathComponent == "Listen" { _ = save() }
    }
}
