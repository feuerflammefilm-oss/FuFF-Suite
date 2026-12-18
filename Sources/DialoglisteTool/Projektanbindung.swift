import FuFFCore
import Foundation

/// Dialogliste im Projekt der Suite: Transkript, EDL, Sprecher-Spuren (Spurbelegung) und Kopfdaten kommen aus dem
/// Projekt; die eigenen Änderungen liegen unter Listen/Dialogliste.fuffdialog.
extension AppModel {
    func verbinde(_ d: ProjektDaten?) {
        guard let d else { return }
        let datei = d.listenDatei("Dialogliste", endung: DialogSession.fileExtension)

        if projectURL?.standardizedFileURL != datei.standardizedFileURL {
            if dirty, let alt = projectURL { _ = saveProject(to: alt) }
            if FileManager.default.fileExists(atPath: datei.path) { openProject(datei) } else { closeAll(); projectURL = datei }
            angewendet = [:]
        }

        var s = session
        var geaendert = false
        if s.produktion != d.produktion { s.produktion = d.produktion; geaendert = true }

        // Transkript: bei jeder Korrektur in der Transkription neu einlesen
        if let t = d.transkript, angewendet["transkript"] != d.transkriptKennung {
            let alteUebersetzung = s.uebersetzung
            s.transkript = nil
            if (try? s.add(t)) != nil { geaendert = true }
            s.uebersetzung = alteUebersetzung
        }
        angewendet["transkript"] = d.transkriptKennung

        // EDLs der aktuellen Fassung
        if !d.edls.isEmpty, angewendet["edl"] != d.edlKennung {
            s.edls = []
            for e in d.edls.sorted(by: { $0.lastPathComponent < $1.lastPathComponent }) { _ = try? s.add(e) }
            s.bildrate = d.bildrate.label
            geaendert = true
        }
        angewendet["edl"] = d.edlKennung

        // OFF-Text: Spuren, die im Projekt als Sprecher belegt sind
        let sprecher = d.spuren([.sprecherScratch, .sprecherFinal])
        if !sprecher.isEmpty, s.sprecherSpuren != sprecher { s.sprecherSpuren = sprecher; geaendert = true }

        if geaendert { session = s }

        // Personen des Projekts: Team mit Funktion Sprecher/in → OFF-Text (mit Namen der Stimme),
        // Protagonist/innen → O-Ton mit Name und Funktion. Eigene Zuordnungen von Hand bleiben unangetastet.
        var zuordnung = session.sprecherZuordnung
        for info in speakers {
            let name = (info.label.components(separatedBy: ",").first ?? info.label).trimmingCharacters(in: .whitespaces).lowercased()
            guard zuordnung[info.label] == nil,
                  let person = d.personen.first(where: { $0.name.lowercased() == name }) else { continue }
            if person.rolle == .team && person.funktion.lowercased().contains("sprech") {
                zuordnung[info.label] = SpeakerSetting(rolle: .sprecher, stimme: person.name)
            } else if person.rolle == .protagonist {
                zuordnung[info.label] = SpeakerSetting(rolle: .person, name: person.name, funktion: person.funktion)
            }
        }
        if zuordnung != session.sprecherZuordnung { session.sprecherZuordnung = zuordnung }
    }

    func sichernImProjekt() {
        if dirty, let u = projectURL, u.deletingLastPathComponent().lastPathComponent == "Listen" { _ = saveProject(to: u) }
    }
}
