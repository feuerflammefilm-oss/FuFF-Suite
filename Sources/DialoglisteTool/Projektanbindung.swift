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
    }

    func sichernImProjekt() {
        if dirty, let u = projectURL, u.deletingLastPathComponent().lastPathComponent == "Listen" { _ = saveProject(to: u) }
    }
}
