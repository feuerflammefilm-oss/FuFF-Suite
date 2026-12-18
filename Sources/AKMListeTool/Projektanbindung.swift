import FuFFCore
import Foundation

/// AKM-Liste im Projekt der Suite: EDL der aktuellen Fassung, Musikspuren laut Spurbelegung und Kopfdaten kommen
/// aus dem Projekt; die Liste (mit Recherche-Ergebnissen) liegt unter Listen/AKM-Liste.fuffakm.
extension AppModel {
    func verbinde(_ d: ProjektDaten?) {
        guard let d else { return }
        let datei = d.listenDatei("AKM-Liste", endung: AKMProjekt.fileExtension)

        if projectURL?.standardizedFileURL != datei.standardizedFileURL {
            if dirty, let alt = projectURL { try? saveProject(to: alt) }
            if FileManager.default.fileExists(atPath: datei.path) { openProject(datei) } else { closeAll(); projectURL = datei }
            angewendet = [:]
        }
        if produktion != d.produktion { produktion = d.produktion }
        if rate != d.bildrate { rate = d.bildrate }

        let musik = d.spuren([.musik])
        let kennung = d.edlKennung + "|" + musik.joined(separator: ",")
        guard !d.edls.isEmpty, angewendet["edl"] != kennung else { return }
        angewendet["edl"] = kennung
        // Bisherige Angaben (Komponist, Verlag …) bleiben über Fassungen hinweg erhalten
        for w in works { saved[w.key] = w }
        let urls = d.edls.sorted { $0.lastPathComponent < $1.lastPathComponent }
        for u in urls { edlOriginalPaths[u] = u.path }
        parse(urls)
        let belegt = Set(musik).intersection(audioTracks)
        musicTracks = belegt.isEmpty ? MusicAnalysis.suggestedMusicTracks(edls.flatMap(\.events)) : belegt
        dirty = true
        // Angaben gleich im Hintergrund suchen (abschaltbar: defaults write at.fuff.suite akm.autoRecherche -bool NO)
        if UserDefaults.standard.object(forKey: "akm.autoRecherche") as? Bool ?? true, !researchTargets.isEmpty {
            researchAll()
        }
    }

    func sichernImProjekt() {
        if dirty, let u = projectURL, u.deletingLastPathComponent().lastPathComponent == "Listen" { try? saveProject(to: u) }
    }
}
