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
        // Sprechernamen aus der Transkription (für „OT“ und den gesprochenen Text) immer frisch lesen
        reloadTranscripts()

        if let f = d.film, project.filmPath != f.path || player.url == nil, angewendet["film"] != d.filmKennung {
            loadFilm(f)
        }
        angewendet["film"] = d.filmKennung

        // EDL der aktuellen Fassung: Spuren laut Spurbelegung vorschlagen, Übernahme wie gewohnt bestätigen
        if !d.edls.isEmpty, angewendet["edl"] != d.edlKennung {
            angewendet["edl"] = d.edlKennung
            let schonDa = Set(project.sources.map(\.name)) == Set(d.edls.map(\.lastPathComponent))
            if !schonDa {
                let mehrere = d.edls.count > 1
                var liste: [PendingEDL] = []
                for u in d.edls {
                    guard let edl = try? EDL.load(u, fps: project.fps) else { continue }
                    let spur = (mehrere ? u.deletingPathExtension().lastPathComponent + " · " : "") + "V"
                    let track: Int
                    switch d.spurbelegung[spur] {
                    case .eigendreh: track = 1
                    case .orfArchiv: track = 2
                    case .stock: track = 3
                    default: track = 0
                    }
                    liste.append(PendingEDL(url: u, edl: edl, track: track))
                }
                if !liste.isEmpty { pendingImport = liste }
            }
        }
    }

    func sichernImProjekt() {
        if dirty, let u = fileURL, u.deletingLastPathComponent().lastPathComponent == "Listen" { _ = save() }
    }
}
