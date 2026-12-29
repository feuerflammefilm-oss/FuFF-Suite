import Foundation

/// Selbsttest des Projektmodells für den Build auf GitHub:
///
///     "FuFF Tools" projekt --selbsttest --ordner build/projekttest \
///         --edl Tests/Insertliste/fixtures/test.edl --edl2 Tests/AKMListe/fixtures/musik_synthetisch.edl \
///         --transkript Tests/Insertliste/fixtures/transkript_funktion.csv
///
/// Legt ein Projekt an, füllt es, speichert, öffnet es wieder und vergleicht. Exit-Code 0 = alles in Ordnung.
public enum ProjektSelbsttest {

    /// Liefert true, wenn die Argumente zum Projekt-Selbsttest gehören (dann wurde er ausgeführt).
    public static func runCLI(_ args: [String]) -> Bool {
        guard args.contains("--selbsttest") else { return false }
        func wert(_ name: String) -> String? {
            guard let i = args.firstIndex(of: name), i + 1 < args.count else { return nil }
            return args[i + 1]
        }
        guard let ordner = wert("--ordner"), let edl = wert("--edl"), let edl2 = wert("--edl2"),
              let transkript = wert("--transkript") else {
            print("Aufruf: projekt --selbsttest --ordner <Ordner> --edl <EDL> --edl2 <EDL> --transkript <CSV>")
            exit(2)
        }
        let fehler = ausfuehren(ordner: URL(fileURLWithPath: ordner), edl: URL(fileURLWithPath: edl),
                                edl2: URL(fileURLWithPath: edl2), transkript: URL(fileURLWithPath: transkript))
        if fehler.isEmpty {
            print("Projekt-Selbsttest: OK")
            exit(0)
        }
        for f in fehler { print("FEHLER: \(f)") }
        exit(1)
    }

    public static func ausfuehren(ordner: URL, edl: URL, edl2: URL, transkript: URL) -> [String] {
        var fehler: [String] = []
        func pruefe(_ bedingung: Bool, _ text: @autoclosure () -> String) {
            if !bedingung { fehler.append(text()) }
        }

        do {
            let fm = FileManager.default
            if fm.fileExists(atPath: ordner.path) { try fm.removeItem(at: ordner) }
            try fm.createDirectory(at: ordner, withIntermediateDirectories: true)

            // 1. Anlegen: Firmenangaben übernehmen, Filmbezogenes leer
            var vorlage = Produktionsdaten()
            vorlage.firma = "Testfirma"
            vorlage.produktionsnummer = "ALT/001"
            var p = try ProjektOrdner.anlegen(in: ordner, titel: "Die Inventur", vorlage: vorlage)
            pruefe(p.url.lastPathComponent == "Die-Inventur.fuffprojekt", "Ordnername: \(p.url.lastPathComponent)")
            for unter in ["EDL", "Transkript", "Export", "projekt.json"] {
                pruefe(fm.fileExists(atPath: p.url.appendingPathComponent(unter).path), "\(unter) fehlt im Projektordner")
            }
            pruefe(p.projekt.produktion.firma == "Testfirma", "Firma nicht übernommen")
            pruefe(p.projekt.produktion.produktionsnummer.isEmpty, "Produktionsnummer aus Vorlage übernommen")
            pruefe(p.projekt.produktion.sendetitel == "Die Inventur", "Sendetitel nicht gesetzt")
            pruefe((try? ProjektOrdner.anlegen(in: ordner, titel: "Die Inventur")) == nil, "Projekt doppelt angelegt")

            // 2. Personen: Funktion setzt die Häkchen vor, von Hand änderbar
            p.projekt.produktion.produktionsnummer = "00/TEST/001"
            let kamera = Person(name: "Kim Beispiel", rolle: .team, funktion: "Kamera")
            let regie = Person(name: "Jennifer Test", rolle: .team, funktion: "Regie")
            var anna = Person(name: "Anna Huber", rolle: .protagonist, funktion: "Entomologin")
            pruefe(kamera.listen == [.abspann, .stabliste], "Kamera vorbelegt: \(kamera.listen)")
            pruefe(regie.listen.isSuperset(of: [.abspann, .akm, .schnittliste]), "Regie vorbelegt: \(regie.listen)")
            pruefe(anna.listen == [.insert, .dialogliste], "Protagonistin vorbelegt: \(anna.listen)")
            anna.listen.remove(.dialogliste)
            p.projekt.personen = [kamera, regie, anna]
            pruefe(p.projekt.personenAuf(.abspann).map(\.name) == ["Kim Beispiel", "Jennifer Test"], "Abspann-Personen falsch")
            pruefe(p.projekt.personenAuf(.insert).map(\.name) == ["Anna Huber"], "Insert-Personen falsch")

            p.projekt.personen.append(Person(name: "Max Gestalter", rolle: .team, funktion: "Autor/Gestaltung"))
            p.projekt.personenInProduktionsdaten()
            pruefe(p.projekt.produktion.regie == "Jennifer Test", "Regie-Kopffeld: \(p.projekt.produktion.regie)")
            pruefe(p.projekt.produktion.autor == "Max Gestalter", "Autor-Kopffeld: \(p.projekt.produktion.autor)")
            pruefe(p.projekt.produktion.produzent.isEmpty, "Produzent-Kopffeld nicht leer")

            // Umbenennen: Name, „Name, Funktion“ und freier Text
            let u = Umbenennung(alt: "Elisbeth Gruber", neu: "Elisabeth Gruber")
            pruefe(u.name("elisbeth gruber") == "Elisabeth Gruber", "Umbenennen: Name")
            pruefe(u.name("Elisbeth Gruber, Ordensschwester") == "Elisabeth Gruber, Ordensschwester", "Umbenennen: Name, Funktion")
            pruefe(u.name("Anna Huber") == nil, "Umbenennen: fremder Name")
            pruefe(u.text("OT Elisbeth Gruber im Garten") == "OT Elisabeth Gruber im Garten", "Umbenennen: Text")
            pruefe(u.text("Elisbeth Gruberin") == nil, "Umbenennen: nur ganze Wörter")
            pruefe(Umbenennung.name("A", [Umbenennung(alt: "A", neu: "B"), Umbenennung(alt: "B", neu: "C")]) == "C", "Umbenennen: Kette")

            // 3. Transkript wird kopiert, Film nur verknüpft
            try p.transkriptSetzen(transkript)
            pruefe(p.projekt.transkriptDatei == "Transkript/\(transkript.lastPathComponent)", "Transkript-Pfad falsch")
            pruefe(fm.fileExists(atPath: p.absolut(p.projekt.transkriptDatei ?? "").path), "Transkript nicht kopiert")
            // Transkript direkt aus der Transkription der Suite: ersetzt das kopierte
            let csv = Data("Start;Ende;Sprecher;Text\r\n00:00:01;00:00:04;\"Anna Huber\";\"Hallo.\"".utf8)
            try p.transkriptSchreiben(csv, dateiname: "Die Inventur Film.csv")
            pruefe(p.projekt.transkriptDatei == "Transkript/Die-Inventur-Film.csv",
                   "Transkript aus der Transkription: \(p.projekt.transkriptDatei ?? "-")")
            pruefe((try? Data(contentsOf: p.absolut(p.projekt.transkriptDatei ?? ""))) == csv, "Transkript aus der Transkription nicht geschrieben")
            try p.transkriptSetzen(transkript)
            pruefe(p.filmGefunden == nil, "Film gefunden, obwohl keiner verknüpft")
            p.projekt.filmPfad = "/gibt/es/nicht/film.mov"
            pruefe(p.filmGefunden == false, "Fehlender Film nicht erkannt")
            p.projekt.filmPfad = transkript.path   // irgendeine vorhandene Datei
            pruefe(p.filmGefunden == true, "Vorhandener Film nicht erkannt")

            // 4. Fassung mit EDL, Spurbelegung von Hand
            let roh = try p.fassungHinzufuegen(name: "Rohschnitt", edls: [edl], bildrate: .standard)
            pruefe(fm.fileExists(atPath: p.absolut(roh.edlDateien[0]).path), "EDL nicht kopiert")
            pruefe(p.projekt.aktuelleFassung?.id == roh.id, "Rohschnitt nicht aktuelle Fassung")
            let spuren = try p.belegteSpuren(roh)
            print("Belegte Spuren Rohschnitt:", spuren.map { "\($0.spur): \($0.clips) Clips, z. B. \($0.beispiele.joined(separator: ", "))" })
            pruefe(spuren.map(\.spur) == ["V", "A1", "A3"], "Spuren: \(spuren.map(\.spur))")
            pruefe(spuren.first?.clips == 4, "Anzahl Clips auf V: \(spuren.first?.clips ?? -1)")
            pruefe(SpurKategorie.vorschlag(spur: "A3", beispiele: ["SPRECHER_TAKE_01.WAV"]) == .sprecherScratch, "Vorschlag Sprecher")
            pruefe(SpurKategorie.vorschlag(spur: "test · A1", beispiele: ["Donauwalzer_Probe.wav", "MUS01"]) == .musik
                   || SpurKategorie.vorschlag(spur: "test · A1", beispiele: ["Donauwalzer_Probe.wav"]) == nil, "Vorschlag Musik")
            pruefe(SpurKategorie.vorschlag(spur: "V", beispiele: ["BB HUBER"]) == .inserts, "Vorschlag Inserts")
            p.projekt.spurbelegung = ["V": .eigendreh, "A1": .interview, "A3": .sprecherScratch]
            pruefe(try p.offeneSpuren(roh).isEmpty, "Nach Zuordnung noch offene Spuren")
            pruefe(p.projekt.spuren(.interview) == ["A1"], "Interview-Spuren falsch")

            // Was die Werkzeuge bekommen: EDL der aktuellen Fassung, Transkript, Spuren je Kategorie, Listen-Ordner
            let d = p.daten
            pruefe(d.edls.map(\.lastPathComponent) == [edl.lastPathComponent], "Werkzeug-EDLs: \(d.edls.map(\.lastPathComponent))")
            pruefe(d.fassung == "Rohschnitt", "Werkzeug-Fassung: \(d.fassung ?? "-")")
            pruefe(d.transkript != nil && d.transkriptStand != nil, "Werkzeug-Transkript fehlt")
            pruefe(d.spuren([.sprecherScratch, .sprecherFinal]) == ["A3"], "Sprecher-Spuren: \(d.spuren([.sprecherScratch, .sprecherFinal]))")
            pruefe(d.produktion.regie == "Jennifer Test", "Werkzeug-Kopfdaten: Regie \(d.produktion.regie)")
            let liste = d.listenDatei("Insertliste", endung: "fuffinsert")
            pruefe(liste.path.hasSuffix(".fuffprojekt/Listen/Insertliste.fuffinsert") && fm.fileExists(atPath: liste.deletingLastPathComponent().path),
                   "Listen-Ordner: \(liste.path)")

            // 5. Export-Verlauf und Dateiname mit Version
            let e1 = p.naechsterExport(liste: "Schnittliste", sender: "ORF", endung: "xlsx")
            pruefe(e1.version == 1, "Erste Version nicht 1")
            pruefe(e1.url.lastPathComponent == "Die-Inventur_Schnittliste_ORF_Rohschnitt_v01.xlsx", "Dateiname: \(e1.url.lastPathComponent)")
            try Data("test".utf8).write(to: e1.url)
            p.exportVermerken(liste: "Schnittliste", sender: "ORF", version: e1.version, datei: e1.url)
            pruefe(p.projekt.exporte.last?.datei == "Export/Die-Inventur_Schnittliste_ORF_Rohschnitt_v01.xlsx", "Verlauf-Pfad: \(p.projekt.exporte.last?.datei ?? "-")")
            pruefe(p.naechsterExport(liste: "Schnittliste", sender: "ORF", endung: "xlsx").version == 2, "Version zählt nicht hoch")
            pruefe(p.naechsterExport(liste: "Schnittliste", sender: "BR", endung: "xlsx").version == 1, "Anderer Sender nicht ab 1")
            pruefe(p.naechsterExport(liste: "AKM-Liste", sender: "ORF", endung: "xlsx").version == 1, "Andere Liste nicht ab 1")

            // 6. Zweite Fassung mit zwei EDLs (mehrere Bildspuren) wird aktuell; neue Spuren sind offen
            let abnahme = try p.fassungHinzufuegen(name: "Abnahme", edls: [edl, edl2], bildrate: .standard)
            pruefe(p.projekt.aktuelleFassung?.id == abnahme.id, "Abnahme nicht aktuelle Fassung")
            pruefe(p.projekt.fassungen.count == 2, "Fassungen: \(p.projekt.fassungen.count)")
            let offen = try p.offeneSpuren(abnahme)
            print("Offene Spuren Abnahme:", offen)
            pruefe(!offen.isEmpty && offen.allSatisfy { $0.contains(" · ") }, "Offene Spuren mit Dateinamen erwartet: \(offen)")

            // 7. Speichern, wieder öffnen, vergleichen
            try p.speichern()
            let wieder = try ProjektOrdner.oeffnen(p.url)
            pruefe(wieder.projekt == p.projekt, "Projekt nach Speichern/Öffnen nicht gleich")

            // 8. Projekt aus neuerer Suite wird abgelehnt, kein Projekt wird erkannt
            var neuer = p.projekt
            neuer.format = Projekt.formatVersion + 1
            try ProjektOrdner.encoder.encode(neuer).write(to: p.url.appendingPathComponent(ProjektOrdner.datei))
            pruefe((try? ProjektOrdner.oeffnen(p.url)) == nil, "Neueres Format nicht abgelehnt")
            pruefe((try? ProjektOrdner.oeffnen(ordner)) == nil, "Ordner ohne projekt.json als Projekt geöffnet")
            try p.speichern()
        } catch {
            fehler.append("Unerwarteter Fehler: \(error.localizedDescription)")
        }
        return fehler
    }
}
