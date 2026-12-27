# FuFF Tools for Directors – Spezifikation für die Umsetzung

Stand: 18. Dezember 2026 · Version 1.0 der Spezifikation

Dieses Dokument beschreibt vollständig, was die **FuFF Tools** ist, wie sie aussieht und wie sie sich verhält.
Es ist so geschrieben, dass ein Entwickler oder eine KI die App **ohne Rückfragen** von Grund auf bauen kann.
Wo eine Entscheidung offen ist, steht ausdrücklich „frei wählbar“. Alles andere ist verbindlich.

---

## 0. Hinweise für die umsetzende KI

1. **Arbeitsweise:** Baue in der Reihenfolge der Meilensteine (Kapitel 17). Jeder Meilenstein muss einzeln
   baubar und testbar sein. Ein Meilenstein ist fertig, wenn alle seine Abnahmekriterien erfüllt sind.
2. **Nichts erfinden:** Wo diese Spezifikation ein Format, einen Zellbezug oder eine Regel nennt, gilt genau das.
   Wo sie schweigt, wähle die einfachste Lösung, die zu den Grundsätzen (Kapitel 2) passt, und schreibe die
   Entscheidung in eine Datei `ENTSCHEIDUNGEN.md`.
3. **Sprache:** Die gesamte Oberfläche ist **Deutsch (Österreich)**. Begriffe genau wie in dieser Spezifikation
   (z. B. „Fassung“, nicht „Version“; „Insertliste“, nicht „Bauchbinden-Liste“). Datumsformat `TT.MM.JJJJ`,
   Monatsnamen österreichisch („Jänner“). Zeitangaben `hh:mm:ss` bzw. `hh:mm:ss:ff`.
4. **Zielgruppe:** Regisseurinnen, Gestalter, Redakteure. Keine Techniker. Jede Meldung in einfachen, ganzen
   Sätzen, ohne Fachjargon, mit einem konkreten nächsten Schritt.
5. **Tests:** Jede Logik, die Dateien liest oder schreibt (EDL, CSV, Excel, Word, Projekt), bekommt einen
   automatischen Test über eine Kommandozeilen-Schnittstelle der fertigen App (Kapitel 16).

---

## 1. Produkt in einem Absatz

Die FuFF Tools ist eine **Mac-App für Dokumentarfilm-Produktionen im Fernsehen**. Man legt für jeden Film ein
**Projekt** an, verknüpft den fertigen Film, fügt die **EDL** aus dem Schnittprogramm hinzu und erstellt ein
**Transkript**. Daraus erzeugt FuFF Tools die Listen, die der Sender (ORF) bei der Abgabe verlangt:
**Schnittliste** (Ausschnitt-Erfassung, Excel), **Insertliste** (Namenseinblendungen, Word), **AKM-Liste**
(Musikaufstellung, Excel) und **Dialogliste** (Text- und Dialogliste, Word). Jede Information – ein Name, eine
Funktion, ein Sendetitel – wird **genau einmal** eingegeben und erscheint automatisch überall, wo sie gebraucht wird.

---

## 2. Grundsätze (verbindlich, gelten für jede Zeile Code)

### 2.1 Regel 1: Einmal erfassen, überall gültig
- Jede Information wird an **genau einer Stelle** gespeichert: im Projekt.
- Listen speichern **keine** Kopien von Projektdaten. Sie sind **Ansichten**, die aus dem Projekt errechnet werden.
- Was eine Liste nicht errechnen kann (z. B. eine von Hand korrigierte Beschreibung einer Schnittliste-Zeile),
  speichert sie als **Ergänzung** in ihrer eigenen Listendatei im Projektordner. Ergänzungen überleben jedes
  Neuberechnen.
- Beispiel: Eine Protagonistin wird einmal in der Personenliste angelegt. Sie erscheint dann in der Transkription
  zur Auswahl als Sprecherin, in der Insertliste als Eintrag und in der Dialogliste als Name beim O-Ton.

### 2.2 Regel 2: Herkunft ist sichtbar
Jede automatisch gefundene Angabe trägt ihre **Herkunft** (z. B. „aus EDL Abnahme“, „aus Transkript“,
„MusicBrainz“, „von Hand“). Die Oberfläche zeigt sie als kleinen grauen Text oder Tooltip. Automatisch gefundene,
unsichere Angaben sind als „bitte prüfen“ markiert und werden nie stillschweigend als sicher behandelt.

### 2.3 Regel 3: Nichts geht verloren
- Automatisches Sichern: Jede Änderung wird spätestens **0,6 Sekunden** danach auf die Festplatte geschrieben.
- Löschen von Einträgen ist umkehrbar (Rückgängig ⌘Z innerhalb der Sitzung; gelöschte Musikwerke bleiben als
  „gelöscht“ gemerkt und wiederherstellbar).
- Dateien des Nutzers (Film, Original-EDLs) werden **nie** verändert oder verschoben.

### 2.4 Regel 4: Lokal und privat
- Alles läuft auf dem Mac. Kein Konto, kein Server, keine Telemetrie.
- Einzige Netzverbindung: die freiwillige Recherche bei **MusicBrainz** in der AKM-Liste. Sie wird vor dem ersten
  Mal bestätigt und sendet nur Titel/Dateinamen von Musikstücken.

### 2.5 Regel 5: Einfach vor vollständig
Lieber eine Funktion weniger als eine, die man erklären muss. Jede Ansicht hat **einen** Hauptknopf.

---

## 3. Plattform und Technik

| Thema | Vorgabe |
|---|---|
| Betriebssystem | **macOS 14 (Sonoma)** oder neuer |
| Prozessoren | Apple Silicon **und** Intel (Universal Binary) |
| Sprache | Swift 6 (Sprachmodus 5 ist erlaubt), **SwiftUI**, AppKit wo nötig (Tastatur, Panels, Video) |
| Projektform | Swift Package (`Package.swift`) mit einer ausführbaren App und mehreren Bibliotheken; kein Xcode-Projekt nötig |
| Spracherkennung | **WhisperKit** und **SpeakerKit** von Argmax (`https://github.com/argmaxinc/argmax-oss-swift`, ab 1.1.0), Modell `large-v3-v20240930_turbo` („Beste Qualität“) bzw. `large-v3-v20240930_626MB` („Schneller“) |
| Video | AVFoundation / AVKit |
| Excel und Word | selbst als Office-Open-XML geschrieben (ZIP über `/usr/bin/zip`), **keine** Fremdbibliothek nötig |
| Übersetzen (Transkription) | Apple Translation, nur ab macOS 15, sonst Hinweis |
| Zusammenfassen (Transkription) | Apple FoundationModels, nur ab macOS 26 mit Apple Intelligence, sonst Hinweis |
| Bauen | Skript `scripts/build_app.sh` baut `FuFF Tools.app` (je Architektur einzeln bauen, dann `lipo`), Icon mit `iconutil`, ad-hoc signiert; GitHub Actions auf `macos-26-intel` |
| Paket-Bezeichner | `at.fuff.suite`, App-Name „FuFF Tools“ |

### 3.1 Aufbau des Codes (Bibliotheken)

```
Sources/
  FuFFSuite/          App: Fenster, Startbildschirm, Werkzeugleiste, Menüs, Projektansicht, Export
  FuFFCore/           Projektmodell, Projektordner, Produktionsdaten, EDL, Bildraten, Timecode, Transkript-CSV,
                      gemeinsamer Filmplayer, Word-/Excel-Schreiber, Prüfregeln
  TranscribeTool/     Transkription (WhisperKit, SpeakerKit)
  SchnittlisteTool/   Schnittliste
  InsertlisteTool/    Insertliste
  AKMListeTool/       AKM-Liste
  DialoglisteTool/    Dialogliste
Resources/            Info.plist, App-Icon, Werkzeug-Symbole, ORF_AKMliste_Vorlage.xlsx
Tests/                Testdaten (EDLs, CSVs, Projekte) und Prüfskripte (Python + openpyxl / python-docx)
```

Jedes Werkzeug liefert der App über eine kleine öffentliche Schnittstelle: seine Ansicht, seine Menüeinträge und eine
Funktion `verbinde(_ daten: ProjektDaten?)`, mit der die App ihm das geöffnete Projekt übergibt (Kapitel 6.6).
Werkzeuge kennen einander **nicht**; sie reden nur über das Projekt.

---

## 4. Begriffe

| Begriff | Bedeutung |
|---|---|
| **Projekt** | ein Film oder eine Folge. Ein Ordner mit der Endung `.fuffprojekt`. |
| **Projektdaten** | Kopfdaten für die Sender-Formulare (Sendetitel, Produktionsnummer …). |
| **Person** | ein Mensch vor (Protagonist/in) oder hinter (Team) der Kamera. |
| **Film** | die fertig geschnittene Videodatei. Wird nur **verknüpft**, nie kopiert. |
| **Fassung** | ein Schnittstand mit eigener EDL: Rohschnitt, Abnahme, Endschnitt, Sendefassung … |
| **aktuelle Fassung** | die Fassung, mit der alle Listen arbeiten. Genau eine. |
| **EDL** | Edit Decision List im Format **CMX3600** aus Avid, Premiere oder Resolve. |
| **Spur** | eine Bild- oder Tonspur der EDL, z. B. `V`, `A1`, oder bei mehreren EDLs `Bild2 · V`. |
| **Spurbelegung** | Zuordnung Spur → Kategorie (Eigendreh, Musik, Sprecher …). |
| **Transkript** | Text des Films mit Zeiten und Sprechern, als CSV im Format von FuFF Transcribe. |
| **Insert / Bauchbinde** | Texteinblendung im Bild (Name + Funktion, Titel, Ort). |
| **O-Ton (OT)** | Originalton einer Person im Bild. |
| **OFF-Text** | Sprechertext aus dem Off. |
| **Overvoice** | eingesprochene Übersetzung eines fremdsprachigen O-Tons. |
| **Liste** | ein Export für den Sender: Schnittliste, Insertliste, AKM-Liste, Dialogliste. |

---

## 5. Der Projektordner

Ein Projekt ist ein Ordner, der alles enthält, was die Listen brauchen. Er lässt sich kopieren und weitergeben.

```
Die-Inventur.fuffprojekt/
  projekt.json                 das Projekt (Kapitel 6), UTF-8, eingerückt, Schlüssel sortiert
  EDL/
    Rohschnitt/film.edl        Kopien der EDLs, je Fassung ein Unterordner
    Abnahme/bild1.edl
    Abnahme/bild2.edl
  Transkript/
    Die-Inventur.csv           Transkript (CSV aus FuFF Transcribe)
  Listen/
    Schnittliste.schnittliste  eigene Ergänzungen der Werkzeuge (JSON)
    Insertliste.fuffinsert
    AKM-Liste.fuffakm
    Dialogliste.fuffdialog
  Export/
    Die-Inventur_Schnittliste_ORF_Abnahme_v01.xlsx
```

Regeln:
- **Anlegen:** Titel eingeben, Ort wählen. Ordnername = Titel, wobei alles außer Buchstaben und Ziffern zu `-` wird,
  mehrfache `-` zu einem, ohne `-` am Anfang/Ende („Die Inventur“ → `Die-Inventur.fuffprojekt`). Existiert der
  Ordner schon: Meldung „Ein Projekt mit diesem Namen gibt es dort schon.“ Die Unterordner `EDL`, `Transkript`,
  `Export` werden sofort angelegt, `Listen` bei Bedarf.
- **EDL hinzufügen:** wird nach `EDL/<Fassungsname>/` **kopiert** (Original bleibt unberührt).
- **Transkript hinzufügen:** wird nach `Transkript/` kopiert; ersetzt ein vorhandenes.
- **Transkripte gehören zum Projekt:** alles, was im Projekt transkribiert wird (Film, Interviews, Rohmaterial),
  liegt als JSON in `Transkript/`. Ein neues Projekt beginnt mit leerer Liste. Genau eines ist das
  **Film-Transkript** (Kennzeichen „Film“); nur dessen CSV nutzen die Listen. Ältere Transkripte ohne Projekt
  (globale Ablage `~/Library/Application Support/Transcribe Anything/Transcripts`) stehen eingeklappt unter
  „Ältere Transkripte ohne Projekt“ und lassen sich ins Projekt holen oder löschen.
- **Sprecher:** zur Auswahl stehen nur Protagonist/innen. Neu benannte Sprecher des Film-Transkripts kommen beim
  Werkzeugwechsel als Protagonist/innen in die Personenliste (ohne „Sprecher N“, OFF, „ohne Insert“).
- **Film:** nur der absolute Pfad wird gespeichert. Ist er beim Öffnen nicht erreichbar: orangener Hinweis
  „Film nicht gefunden – Festplatte angeschlossen? Sonst neu verknüpfen.“ mit Knopf „Neu verknüpfen …“.
- **Öffnen:** Ordner wählen (auch `projekt.json` darin). Hat `projekt.json` ein höheres `format` als die App kennt:
  „Dieses Projekt wurde mit einer neueren FuFF Tools gespeichert. Bitte die App aktualisieren.“
- **Zuletzt verwendet:** die letzten 8 Projekte, nur solche, die noch existieren.

---

## 6. Datenmodell

Alle Zeitstempel als ISO 8601 (Sekunden genau). Alle Felder beim Lesen tolerant: fehlende Felder bekommen den
Standardwert, unbekannte Felder werden beim Speichern **unverändert mitgeschrieben** (Feld `extra`).

### 6.1 `projekt.json`

```json
{
  "format": 1,
  "produktion": { "...": "siehe 6.2" },
  "personen": [ { "...": "siehe 6.3" } ],
  "filmPfad": "/Volumes/Schnitt/Inventur/Die_Inventur_Abnahme.mov",
  "transkriptDatei": "Transkript/Die-Inventur.csv",
  "fassungen": [ { "...": "siehe 6.4" } ],
  "aktuelleFassungID": "6F3C…",
  "spurbelegung": { "V": "eigendreh", "A1": "interview", "A3": "sprecherScratch", "A5": "musik" },
  "exporte": [ { "...": "siehe 6.5" } ]
}
```

### 6.2 Produktionsdaten (Kopfdaten für Sender-Formulare)

Alle Felder Text, außer `aufzeichnung` (Ja/Nein, Standard Ja).

| Feld | Bedeutung | Eingabe |
|---|---|---|
| `sendetitel` | Titel des Films | Projektansicht |
| `untertitel` | Untertitel | Projektansicht |
| `produktionsnummer` | Produktionsnummer des Senders | Projektansicht |
| `folgenummer` | Folge | Projektansicht |
| `materialnummer` | Materialnummer | Projektansicht |
| `produktionsart` | Eigenproduktion / Auftragsproduktion / Koproduktion (Auswahl) | Projektansicht |
| `sendedatum1`, `sendezeit1Von`, `sendezeit1Bis` | Erstausstrahlung | Projektansicht |
| `sendedatum2`, `sendezeit2Von`, `sendezeit2Bis` | Wiederholung | Projektansicht |
| `sendebereich` | z. B. ORF 2 | Projektansicht |
| `aufzeichnung` | Aufzeichnung (sonst Live) | Projektansicht |
| `redaktion`, `sendungsverantwortlich`, `fuerRichtigkeit` | Personen beim Sender | Projektansicht |
| `regie`, `regieassistenz`, `produzent`, `autor`, `sprecher` | **werden nicht eingegeben**, sondern aus der Personenliste errechnet (6.3) | – |
| `firma`, `telefon`, `verfasserCode`, `abteilung`, `nummer` | Firmenangaben | Einstellungen, für jedes neue Projekt vorausgefüllt |

**Errechnete Felder** (Regel 1): Beim Sichern werden aus den Team-Personen (Rolle Team) die Kopffelder gesetzt,
mehrere Namen mit `, ` getrennt, Vergleich der Funktion in Kleinbuchstaben:
- `regie` ← Funktion enthält „regie“, aber nicht „assist“
- `regieassistenz` ← Funktion enthält „regieassist“
- `produzent` ← enthält „produzent“
- `autor` ← enthält „autor“ oder „gestalt“ oder ist genau „buch“
- `sprecher` ← enthält „sprecher“
- `redaktion` ← enthält „redaktion“ oder „redakteur“ (nur wenn Team-Personen dieser Funktion existieren; sonst bleibt die Eingabe)

### 6.3 Person

```json
{ "id": "UUID", "name": "Anna Huber", "rolle": "protagonist", "funktion": "Entomologin",
  "listen": ["insert", "dialogliste"], "notiz": "" }
```

- `rolle`: `protagonist` (vor der Kamera) oder `team` (hinter der Kamera).
- `funktion`: frei, mit Vorschlägen: Regie, Buch, Autor/Gestaltung, Kamera, Ton, Schnitt, Produzent,
  Produktionsleitung, Redaktion, Sprecher/in, Regieassistenz, Musik, Grafik, Farbkorrektur, Tonmischung, Recherche.
- `listen`: Häkchen, wo die Person erscheint: `insert`, `abspann`, `dialogliste`, `akm`, `schnittliste`, `stabliste`.
- **Vorbelegung der Häkchen** beim Anlegen und bei Änderung von Rolle/Funktion (solange der Nutzer die Häkchen
  dieser Person nicht selbst geändert hat):
  - Protagonist/in → `insert`, `dialogliste`
  - Team → immer `abspann`, `stabliste`; zusätzlich
    - Regie (nicht Assistenz) → `akm`, `schnittliste`
    - Produzent / Produktion → `akm`, `schnittliste`
    - Redaktion / Redakteur → `schnittliste`
    - Sprecher → `dialogliste`
- `abspann` und `stabliste` werden in 1.0 nur gespeichert (für spätere Exporte).

### 6.4 Fassung

```json
{ "id": "UUID", "name": "Abnahme", "edlDateien": ["EDL/Abnahme/bild1.edl", "EDL/Abnahme/bild2.edl"],
  "bildrate": "25", "angelegt": "2026-12-17T10:12:00Z" }
```
- Namensvorschlag für neue Fassungen: 1. „Rohschnitt“, 2. „Abnahme“, 3. „Sendefassung“, danach „Fassung N“.
- Der Name ist **jederzeit änderbar** (Klick auf den Namen). Er erscheint in Export-Dateinamen.
- Eine neue Fassung wird automatisch zur aktuellen. Jede andere Fassung lässt sich „Zur aktuellen machen“.
- Bildraten: `23,976`, `24`, `25` (Standard), `29,97`, `30`, `50`, `59,94`, `60`.
  Vorschlag aus der EDL: größte Frame-Zahl in den Timecodes ≥ 50 → 50; ≥ 25 → 30; sonst 25.

### 6.5 Export-Verlauf

```json
{ "liste": "Schnittliste", "sender": "ORF", "fassungID": "UUID", "version": 3,
  "datei": "Export/Die-Inventur_Schnittliste_ORF_Abnahme_v03.xlsx", "datum": "…" }
```

### 6.6 `ProjektDaten` – was ein Werkzeug vom Projekt bekommt

Die App baut bei jeder Änderung am Projekt und bei jedem Werkzeugwechsel dieses Paket und gibt es dem Werkzeug vorne:

| Feld | Inhalt |
|---|---|
| `ordner` | URL des Projektordners |
| `titel` | Sendetitel (leer: Ordnername) |
| `film` | URL des Films, nur wenn erreichbar |
| `fassung` | Name der aktuellen Fassung |
| `edls` | absolute URLs der EDL-Kopien der aktuellen Fassung |
| `bildrate` | Bildrate der aktuellen Fassung |
| `transkript` | URL der Transkript-CSV, falls vorhanden |
| `transkriptStand` | Änderungsdatum der Transkript-Datei (damit Werkzeuge Neufassungen erkennen) |
| `produktion` | Produktionsdaten inkl. errechneter Felder |
| `personen` | alle Personen |
| `spurbelegung` | Spur → Kategorie |

Ein Werkzeug merkt sich, was es schon übernommen hat (je Art eine Kennung: Filmpfad; Fassung + EDL-Pfade;
Transkriptpfad + Stand), und lädt nur neu, was sich geändert hat. Es **überschreibt nie** Ergänzungen des Nutzers.
Beim Wechsel zu einem anderen Werkzeug sichert jedes Werkzeug seine Listendatei unter `Listen/`.

---

## 7. Dateiformate

### 7.1 EDL (CMX3600) – Lesen

- **Zeichensatz:** UTF-8 versuchen, sonst Windows-1252, MacRoman, ISO-Latin-1.
- **Zeilenenden:** `\r\n`, `\r`, `\n`.
- `TITLE:` → Titel. `FCM: DROP FRAME` → Drop-Frame (bei `NON-DROP` nicht).
- **Ereigniszeile** (Regulärer Ausdruck):
  `^(\d{1,6})\s+(\S+)\s+(\S+)\s+(C|D|W\d{1,3}|K|KB|KO)\s+(?:(\d{1,4})\s+)?TC\s+TC\s+TC\s+TC\s*$`
  mit `TC = \d{1,2}:\d{2}[:;.]\d{2}[:;.,]\d{2}`. Felder: Nummer, Reel, Kanal, Übergang, (Dauer), Source-In,
  Source-Out, Record-In, Record-Out.
- **Kanäle:** `V` → V; `A`/`A1` → A1; `A2` → A2; `AA` → A1+A2; `B`, `A/V`, `V/A` → V+A1; `AA/V`, `V/AA` → V+A1+A2;
  `NONE` → keine; `A3`…`A99` → diese Spur. Unbekannt → Warnung, Zeile überspringen.
- **`AUD 3 4`** direkt nach einem Ereignis: dasselbe Ereignis zusätzlich auf A3 und A4.
- **Clipnamen:** `* FROM CLIP NAME: …` gehört zum Ereignis (bei Blenden zum ausgehenden Clip);
  `* TO CLIP NAME: …` nur bei Übergängen ≠ `C` zum eingehenden Clip (Avid schreibt es auch bei Schnitten – dann ignorieren).
- **Blenden:** zwei Zeilen mit gleicher Nummer: die erste ist der ausgehende, die zweite der eingehende Clip.
- Ignorieren: `M2 `, `|C:`, `SPLIT:`, `>>>`, `EFFECTS NAME IS`, Kommentarzeilen `*` ohne bekannten Inhalt.
- Ungültiger Timecode (Frames ≥ Bildrate) → Warnung „Zeile N: Ereignis X nicht übernommen (ungültiger Timecode – Bildrate prüfen)“.
- Record-Out < Record-In → Warnung, überspringen. Ereignisse mit Länge 0 werden verworfen.
- **Mehrere EDLs je Fassung** (eine je Bildspur): Spurnamen bekommen den Dateinamen ohne Endung vorangestellt,
  getrennt durch `" · "`, z. B. `bild2 · V`, `bild2 · A1`.
- Keine Ereignisse gefunden → Warnung „Keine Ereignisse gefunden – ist das eine CMX3600-EDL?“.

### 7.2 Timecode
- Intern **immer Frames** (Ganzzahl) bei der Bildrate der Fassung. Anzeige erst bei der Ausgabe.
- `hh:mm:ss:ff` → Frames; Drop-Frame nur bei 29,97/59,94 (`;` oder `,` als Trenner oder FCM DROP):
  2 (bzw. 4) Frame-Nummern je Minute ausgelassen, außer jede 10. Minute.
- Eingabe von Hand tolerant: `10:04:51:12`, `10:04:51` (Frame 0), `04:51` (mm:ss), Ziffern wie am Schnittplatz
  `100451` = 10:04:51, `451` = 00:04:51.

### 7.3 Transkript-CSV (Format von FuFF Transcribe) – Lesen und Schreiben
- UTF-8 **mit BOM**, Zeilenende `\r\n`, Trennzeichen **Semikolon**, Text in doppelten Anführungszeichen,
  `"` im Text verdoppelt.
- Kopfzeile genau: `Start;Ende;Sprecher;Text`
- Zeiten: `hh:mm:ss` (mit Start-Timecode) oder `mm:ss` bzw. `h:mm:ss`.
- Sprecher: Name aus der Transkription (`Anna Huber`), Name mit Funktion (`Anna Huber, Entomologin`) oder generisch
  (`Sprecher 3`). „Generisch“ = `^(sprecher|speaker|person|spk)\s*\d+$` (Groß-/Kleinschreibung egal).
- Sonderbezeichnungen: „Off Stimme“, „Off“, „Sprecher“, „Sprecherin“ = OFF-Text; „ohne Insert“ = Person ohne Namen.
- Beispiel:
  ```
  Start;Ende;Sprecher;Text
  00:00;00:08;"Sprecher 1";"Im Herbst beginnt im Museum die große Inventur."
  00:09;00:20;"Anna Huber, Entomologin";"Wir haben hier ungefähr zwei Millionen Käfer."
  ```

### 7.4 Produktionsdaten-Datei `.fuffprod`
JSON mit den Feldern aus 6.2 (für den Austausch mit älteren FuFF-Werkzeugen). In 1.0 nur Export, kein Import.

---

## 8. Die App: Fenster, Start, Navigation

### 8.1 Startbildschirm (ohne geöffnetes Projekt)
- Mitte: Logo „FuFF Tools“ mit gelbem Strich (#F5B800), darunter drei große Knöpfe:
  **Neues Projekt** (⌘N), **Projekt öffnen …** (⌘O), und die Liste **Zuletzt verwendet** (Name, Ort, Datum).
- Ein Projektordner, der auf das Fenster gezogen wird, öffnet sich.
- Ohne Projekt gibt es **keine** Listen. (Die Werkzeugleiste ist ausgeblendet.)

### 8.2 Hauptfenster mit Projekt
- Ein Fenster, Mindestgröße 1000 × 600, Standard 1400 × 820.
- **Links: Werkzeugleiste**, 96 pt breit, Hintergrund `.bar`:
  - oben: Logo (Filmrolle mit Flamme, einfarbig, passt sich Hell/Dunkel an), darunter „FuFF Tools“, gelber Strich,
    darunter der Projekttitel klein in Grau (zwei Zeilen max.).
  - darunter die Werkzeuge als Symbole (56 × 43 pt) mit Namen (Caption):

    | Kürzel | Werkzeug | Reiterfarbe des Symbols |
    |---|---|---|
    | ⌃⌘1 | Projekt | Grau |
    | ⌃⌘2 | Transkription | Türkis #0E9AA7 |
    | ⌃⌘3 | Schnittliste | Gelb #F5B800 |
    | ⌃⌘4 | Insertliste | Magenta #A8418C |
    | ⌃⌘5 | AKM-Liste | Blau #1C6FD1 |
    | ⌃⌘6 | Dialogliste | Grün #6AAA3A |

  - Gewähltes Werkzeug: Hintergrund in seiner Farbe mit 22 % Deckkraft, links ein 3 pt breiter Balken in voller Farbe.
  - Symbolstil: schwarzer Ordner mit farbigem Reiter oben rechts, weiße Motive (Wellenform→Dokument; Filmstreifen
    mit Abspielkopf; Filmkader+Zeilen; Note+Häkchen; Sprechblasen).
- **Rechts:** das gewählte Werkzeug. Jedes Werkzeug behält seinen Zustand, wenn man wechselt.
- Das zuletzt gewählte Werkzeug wird gemerkt.

### 8.3 Menüs
- **Ablage:** Neues Projekt (⌘N), Projekt öffnen … (⌘O), Zuletzt verwendet ▸, Projekt schließen (⇧⌘W),
  Trennlinie, dann die Einträge des aktiven Werkzeugs (z. B. „Film laden …“), **Exportieren …** (⌘E, Kapitel 15).
- **Werkzeug-Menüs** erscheinen nur für das aktive Werkzeug (z. B. „Wiedergabe“ und „Zeilen“ bei der Schnittliste).
- **Darstellung:** die Werkzeuge mit ⌃⌘1–6.
- ⌘W schließt **nie** das Fenster mit einem Projekt ohne Nachfrage.

### 8.4 Tastatur – wem gehören die Tasten?
- Tasten **ohne** ⌘/⌥/⌃ (Pfeile, Leertaste, J K L, A, S) gehören dem **Film des aktiven Werkzeugs**,
  außer der Cursor steht in einem Textfeld.
- In einem **einzeiligen** Textfeld gelten ↑ und ↓ trotzdem für den Film (sie haben dort sonst keine Aufgabe).
- **Esc** beendet das Tippen (Fokus aus dem Textfeld); danach gehören alle Tasten wieder dem Film.
- Tasten wirken nur, wenn das Werkzeug vorne ist und kein Dialog offen ist.

---

## 9. Gemeinsamer Filmplayer (FuFFCore)

Ein Player für alle Werkzeuge mit Film (Projekt-Vorschau, Transkription, Schnittliste, Insertliste).

| Funktion | Verhalten |
|---|---|
| Laden | Datei verknüpfen; Länge, Bildrate und **Start-Timecode** aus der Timecode-Spur (`tmcd`) lesen, falls vorhanden |
| Abspielen/Anhalten | Leertaste (ohne Textfokus) bzw. ⌥Leertaste immer |
| Tempo | **1×, 2×, 10×** (Segment-Auswahl; ⌥1, ⌥2, ⌥3) |
| ← / → | 1 Sekunde zurück / vor |
| ↑ / ↓ | **5 Sekunden vor / zurück** (↑ = vor!) |
| ⇧← / ⇧→ | 1 Bild zurück / vor (bildgenau) |
| A / S | zum vorigen / nächsten **Schnitt der EDL** |
| J / K / L (Modus „J K L“) | J rückwärts, K Stopp, L vorwärts; mehrfach drücken = schneller (1× → 2× → 10×) |
| Anzeige | großer Timecode `hh:mm:ss:ff` (Sendungs-Timecode = Film-Start-TC + Position), Tempo-Anzeige „▶ 2×“ / „◀ 10×“ wenn ≠ 1× |

**Bildgenaues Springen:** Ziel-Frame `f` → Zeit `(f + 0,1) / fps` mit Toleranz 0 suchen, damit sicher Bild `f`
angezeigt wird. Beim Sprung zu einem Schnitt hält der Film an und zeigt das **erste Bild des neuen Schnitts**.

**Schnitte** = alle Record-In und Record-Out der Bildspur-Ereignisse der aktuellen Fassung, sortiert, nur innerhalb
des Films. Ohne EDL: die Zeilenanfänge der Liste.

Umschalter in Schnittliste und Insertliste: **„±1 s / ±5 s“** (Pfeile wie oben) oder **„J K L“**
(dann ←/→ = 1 Bild, ↑ = nächster, ↓ = voriger Schnitt). Die Wahl wird gemerkt.

---

## 10. Werkzeug „Projekt“

Zwei Spalten (unter 900 pt Breite untereinander).

### 10.1 Linke Spalte: Projektdaten und Personen
- **Projektdaten:** Formular mit den Feldern aus 6.2 (ohne die errechneten). Unter jedem errechneten Feld ein grauer
  Hinweis, woher es kommt („Regie: aus der Personenliste – Jennifer Test“).
- **Personen:** Tabelle mit Spalten Name · Rolle (Auswahl) · Funktion (Feld mit Vorschlägen) · Häkchen je Liste
  (Insert, Abspann, Dialogliste, AKM, Schnittliste). Knopf „Person hinzufügen“ (⌘N in dieser Ansicht).
  Löschen mit Rückfrage, wenn die Person in einer Liste vorkommt.

### 10.2 Rechte Spalte: Dateien
1. **Film:** Name und Pfad, Knopf „Film verknüpfen …“ / „Anderen Film …“. Darunter **Vorschau** (max. 640 × 300 pt)
   mit Standard-Bedienelementen. Hinweis, wenn nicht gefunden.
2. **Fassungen (EDL):** Liste, neueste oben. Je Zeile: Auswahlkreis (aktuell), **Name als Textfeld (umbenennbar)**,
   darunter grau: Dateinamen · Bildrate · Datum. Rechts: „aktuell – alle Listen nutzen diese“ bzw. „Zur aktuellen machen“.
   Knopf „Fassung hinzufügen …“; EDL-Dateien können auch auf die Box gezogen werden.
   **Dialog „Neue Fassung“:** Name (Vorschlag), Bildrate (Vorschlag aus EDL), Knopf „Hinzufügen“; danach im selben
   Dialog die Spurbelegung (10.3) mit Knopf „Fertig“.
3. **Spurbelegung** der aktuellen Fassung (10.3).
4. **Transkript:** Dateiname und Stand. Knöpfe „Transkript wählen …“ (CSV) und „In der Transkription erstellen“
   (wechselt zum Werkzeug Transkription).

### 10.3 Spurbelegung
- Tabelle aller **belegten** Spuren der Fassung: Spur · Anzahl Clips · bis zu 3 Beispiel-Clipnamen · Kategorie (Auswahl).
- Kategorien Bild: Eigendreh, ORF-Archiv, Stock, Inserts. Ton: Interview, Atmo, Sprecher (Scratch), Sprecher (final),
  Musik. Außerdem: Sonstiges, ignorieren.
- **Vorschläge** (nur für Spuren ohne Zuordnung; Clipnamen in Großbuchstaben verglichen):
  - Tonspur (Spurname beginnt nach dem letzten `" · "` mit `A`):
    SPRECH/VOICE/VO_/„VO “/OFF/SCRATCH → Sprecher (Scratch); MUSIK/MUSIC/MUS0/MUS_/APM/SCORE → Musik;
    ATMO/AMBI/SFX/GERÄUSCH → Atmo; INTERVIEW/IV_/„IV “ → Interview.
  - Bildspur: „BB “/BAUCHBINDE/INSERT/GRAFIK/TITEL → Inserts; ORF/ARCHIV → ORF-Archiv;
    STOCK/GETTY/SHUTTERSTOCK/POND5/STORYBLOCKS → Stock; sonst Eigendreh.
- Die Belegung gilt fürs Projekt (Schlüssel = Spurname) und wird für neue Fassungen übernommen.
  Neue, unbelegte Spuren sind orange markiert („noch nicht zugeordnet“).

**Abnahme Projekt:** Neues Projekt anlegen, Person „Jennifer Test, Regie“ anlegen → Kopffeld Regie zeigt „Jennifer Test“;
EDL hinzufügen → Kopie liegt in `EDL/Rohschnitt/`; Fassung in „Endschnitt“ umbenennen → Name bleibt nach Neustart;
Film verknüpfen → Vorschau spielt; Projekt schließen und öffnen → alles gleich.

---

## 11. Werkzeug „Transkription“

### 11.1 Aufbau
- **Seitenleiste** (240–380 pt): Abschnitt **Projekt** mit Knopf „Film transkribieren“ (nur wenn Film verknüpft);
  Abschnitt **Geladen / in Arbeit** (Aufträge); Abschnitt **Transkripte** (alle, neueste oben; Ordnersymbol bei dem,
  das zum Projekt gehört). Kontextmenü: „Ins Projekt übernehmen“, „Zurücksetzen und neu transkribieren …“,
  „Originaldatei im Finder zeigen“, „Löschen“ (in den Papierkorb).
- **Leerer Zustand:** großer Knopf „Film aus dem Projekt transkribieren“, darunter „Dateien auswählen …“ und
  „Teile einer Aufnahme …“.

### 11.2 Auftrag anlegen und starten
- Dateien laden (Audio: wav, aif, aiff, mp3, m4a, aac, flac, ogg, opus, caf, wma; Video: mov, mp4, m4v, mkv, avi,
  mxf, webm, mts, m2ts, mpg, mpeg, 3gp; Ordner werden durchsucht).
- **Teile einer Aufnahme** (⌥⌘O): mehrere Dateien werden nach Dateinamen natürlich sortiert (`_2` vor `_10`),
  ihr Ton **aneinandergehängt** und als **ein** Transkript behandelt. Anzeige „Datei_001.wav + 3 Teile“.
- Geladene Aufträge warten auf **„Los“**. Einstellungen davor (werden gemerkt):
  Sprache (Automatisch + 22 Sprachen), Sprecher (Automatisch, Nur eine Person, 2–10 Personen),
  Genauigkeit (Beste Qualität / Schneller), Start-Timecode `hh:mm:ss` (leer = 00:00:00).
- Fortschritt: Phase („Audio wird gelesen (Teil 2 von 4)“, „Sprecher werden erkannt“, „Wird transkribiert“) mit Balken.
  Wenn die Dauer einer Phase unbekannt ist: unbestimmter Balken und „läuft seit m:ss“. Darunter „Bisher erkannt“ mit
  dem laufenden Text. Abbrechen jederzeit. Am Ende Ton „Glass“.
- Der Mac darf während der Transkription nicht einschlafen.

### 11.3 Ablauf der Erkennung
1. Ton als 16 kHz Mono Float lesen (bei Teilen nacheinander anhängen).
2. Sprecher erkennen (SpeakerKit/Pyannote), auch bei „1 Sprecher“ (zeigt, wo gesprochen wird).
3. Whisper transkribiert mit Wortzeiten.
4. Lücken: Stellen ≥ 1,5 s, an denen gesprochen, aber nichts erkannt wurde, einzeln nachtranskribieren; unsichere
   oder erfundene Sätze verwerfen.
5. Wörter den Sprechern zuordnen; Absätze bei Sprecherwechsel, Pause ≥ 5 s oder nach 45 s.

### 11.4 Transkript-Ansicht
- Kopf: Titel (änderbar), Sprache, Dauer. Darunter **Sprecher-Chips** in Sprecherfarbe: Textfeld für den Namen und
  ein Personen-Menü mit allen Personen des Projekts (Protagonist/innen zuerst, dann Team). Ein Name gilt für alle
  Absätze dieses Sprechers.
- Text: je Absatz Zeitstempel (klickbar = Film springt hin und spielt), Sprechername (Menü: anderen Sprecher wählen),
  bearbeitbarer Text. Enter teilt einen Absatz, Rücktaste am Anfang fügt mit dem vorigen zusammen.
  Das aktuell gesprochene Wort wird beim Abspielen hervorgehoben, die Ansicht scrollt mit (abschaltbar).
- **Filmfenster rechts** (360 pt breit, 16:9), wenn die Quelle ein Bild hat: läuft mit dem Ton mit, springt beim Klick
  in den Text; darunter „Spricht gerade: Anna Huber“ mit Farbpunkt.
- Unten Abspielleiste: −5 s, Abspielen, +5 s, Zeit, Regler, Länge, Tempo (0,75×–2×), „Mitscrollen“.
- Sprecherfarben (der Reihe nach): Blau, Orange, Grün, Rot, Lila, Türkis, Braun, Rosa.

### 11.5 Verbindung zum Projekt
- Ein Auftrag aus „Film aus dem Projekt transkribieren“ gehört zum Projekt.
- Ein vorhandenes Transkript, dessen Quelldatei genau der Projektfilm ist, gehört automatisch zum Projekt
  (das neueste, falls mehrere), solange dem Projekt noch keines zugeordnet ist.
- **Jede Änderung** an einem Projekt-Transkript (Text, Sprechername) schreibt nach 0,6 s die CSV (7.3) nach
  `Transkript/<Titel>.csv` im Projekt.

### 11.6 Exporte der Transkription (Menü „Exportieren“)
Text (TXT, mit/ohne Zeitstempel), Word (DOCX), PDF, Tabelle (CSV, 7.3), Untertitel SRT und VTT
(Zeilenlänge 32/37/42 Zeichen, Sprechernamen ein/aus). „Text kopieren“.

**Abnahme Transkription:** Film aus Projekt transkribieren → CSV liegt im Projekt; Sprecher 2 in der Transkription
„Anna Huber“ nennen → CSV im Projekt zeigt „Anna Huber“; vier Rekorder-Teile als ein Transkript → Zeiten laufen
über alle Teile durch.

---

## 12. Werkzeug „Schnittliste“ (ORF-Ausschnitt-Erfassung)

### 12.1 Zweck
Jede sichtbare Einstellung der Sendung mit TC-In, TC-Out, Länge, Beschreibung, Quelle, Herkunft und Rechteumfang.

### 12.2 Eingaben aus dem Projekt
Film, EDLs der aktuellen Fassung, Bildrate, Kopfdaten, Spurbelegung, Transkript (für OT-Namen und gesprochenen Text).

### 12.3 Datenmodell der Liste (`Listen/Schnittliste.schnittliste`, JSON)
- **Shots:** sichtbare Stücke der Sendung. Bei mehreren Bildspuren gewinnt die **oberste** Spur (V3 vor V2 vor V1).
- **Zeilen:** `start`, `end` (Frames, Sendungs-Timecode), `motiv` (Beschreibung, optional), `categoryID` (Quelle,
  optional = automatisch), `herkunft`, `rechte` (optional = Vorbelegung der Quelle), `manual` (Grenzen von Hand gesetzt).
- **Quellen (Kategorien):** V1 „Eigendreh“ (Herkunft: Produktionsfirma aus den Firmenangaben, Rechte „alle Rechte
  abgegolten“), V2 „ORF-Archiv“ (Herkunft „ORF-Archiv“, Rechte „nur für diese Produktion“), V3 „Fremdmaterial/Stock“
  (Rechte „nur für diese Produktion“). Aus der Spurbelegung: Eigendreh→1, ORF-Archiv→2, Stock→3; Inserts und
  „ignorieren“ erzeugen keine Zeilen.
- **Clip-Regeln:** Muster mit `*` (ohne Groß-/Kleinschreibung) → Quelle oder „weglassen“, z. B. `*.PSD` und `TITEL*`
  weglassen (Standard), `NATURHIS_*` → ORF-Archiv, `KÖBERL*` → Motiv „Interview Christian Köberl“.
- **Einstellungen:** Zusammenfassen „gleicher Clip“ (Standard) oder „gleiche Quelle“; Mindestlänge 1 s (kürzere
  Stücke an die vorige Zeile); Einrasten auf EDL-Schnitt 12 Frames; OT-Name nur beim ersten OT einer Person (Standard an).

### 12.4 Zeilen bilden
1. Shots aus den EDLs (Regeln anwenden, weggelassene Clips entfernen).
2. Benachbarte Shots mit gleichem Schlüssel (Clipname bzw. Quelle) zu einer Zeile zusammenfassen.
3. Stücke kürzer als die Mindestlänge an die vorige Zeile hängen.
4. Von Hand bearbeitete Zeilen (`manual`) bleiben beim Neuberechnen unverändert; automatische Zeilen füllen nur die Lücken.
5. Quelle einer Zeile: von Hand gesetzt, sonst die Quelle, die in der Zeile **am längsten** zu sehen ist.
6. Neue Fassung: Dialog „EDL übernehmen“ mit den Dateien, je Datei die vorbelegte Bildspur (aus der Spurbelegung),
   Auswahl „Bisherige Zeilen behalten (nur Schnitte und Quellen aus der EDL)“ oder „Zeilen neu bilden“.

### 12.5 Ansicht
- Oben einklappbar: Kopfdaten (nur Anzeige, Quelle Projekt; Datum, Sendedatum, Gesamtlänge änderbar).
- Mitte oben: **Film** (min. 280 pt hoch) mit Zeitleiste; darunter **Mitschreib-Bereich**: aktuelle Zeile mit
  TC-In/Out, Beschreibungsfeld (Vorschläge beim Tippen aus Glossar, Personen, Orten), Knöpfe
  Abspielen · Tempo 1×/2×/10× · Tastenmodus · **◀ Schnitt** · **Schnitt ▶** · **OT** · **Schnitt ⏎**,
  darunter eine Zeile mit den Tastenkürzeln.
- Mitte unten: **Tabelle** (Nr., TC IN, TC OUT, LÄNGE, MOTIV/BESCHREIBUNG, QUELLE in Quellenfarbe, HERKUNFT, RECHTE),
  rechts **Detail** der gewählten Zeile(n) (300–520 pt).
- Unten Statuszeile: Anzahl Zeilen, Summe, offene Angaben.
- Archiv- und Stock-Zeilen sind farbig markiert (Quellenfarbe als Punkt und blasser Zeilenhintergrund).

### 12.6 Bedienung beim Mitschreiben
- **⏎ außerhalb des Feldes:** Schnitt **genau an der Filmposition** (nur ein EDL-Schnitt höchstens 2 Bilder daneben
  zieht an). Die neue Zeile beginnt, das Beschreibungsfeld hat sofort den Cursor.
- **⏎ im Beschreibungsfeld:** Beschreibung fertig – der Film springt zum nächsten EDL-Schnitt (ohne EDL bleibt er
  stehen). Dort schneidet das nächste ⏎. Ablauf: ⏎ Schnitt, tippen, ⏎ weiter, ⏎ Schnitt …
- **Lückenlos:** Out einer Zeile = In der nächsten. Die letzte Zeile zeigt als Out „offen“; im Export endet sie mit
  dem Film.
- **⇥** übernimmt den Vorschlag. **⌘D** wie vorige Zeile. **⌃O** / Knopf „OT“: fügt „OT Name“ ein, Name = wer im
  Transkript an der Filmposition spricht (±1 s); generische Sprecher ergeben nur „OT “.
- ⌃←/⌃→ letzten Schnitt 1 Bild früher/später, ⌃⇧←/⌃⇧→ 1 Sekunde.
- ⌘J zusammenfassen (≥ 2 Zeilen markiert), ⇧⌘J an EDL-Schnitten teilen, „Wo die Quelle wechselt trennen“, Zeile löschen
  (Zeit geht an die vorige Zeile). ⌃1…⌃9 Quelle setzen.
- Sprechernamen werden bei jedem Wechsel zur Schnittliste frisch aus dem Transkript gelesen.

### 12.7 Export (Excel, Blatt „Ausschnitterfassung“)
Querformat A4, auf eine Seite Breite, Zeile 9 wiederholt sich beim Druck, Fenster bei Zeile 10 fixiert.
Spaltenbreiten A–J: 5,5 · 14 · 14 · 23 · 44 · 21 · 8,5 · 21 · 21 · 48.
Zeitwerte als Excel-Zeit (Sekunden / 86400) mit Format `hh:mm:ss`; Daten als Excel-Datum `TT.MM.JJJJ`.

| Zelle(n) | Inhalt |
|---|---|
| A1:H1 (verbunden) | „AUSSCHNITT-ERFASSUNG“ (Titel, fett, groß) |
| I1 / J1 | „DATUM:“ / Datum |
| A2:B2 / C2:H2 | „Titel:“ / Sendetitel |
| I2 / J2 | „SENDEDATUM:“ / Sendedatum |
| A3:C3 / D3:E3 | „Prod.Nummer:“ / Produktionsnummer |
| F3 / G3:H3 | „Material-Nummer:“ / Materialnummer |
| I3 / J3 | „GESAMTLÄNGE:“ / Gesamtlänge (Film, sonst EDL) |
| A4:C4 / D4:E4 | „Produktionsart:“ / Produktionsart |
| F4:H4 | „Eigenproduktionen/Auftragsproduktion/Koproduktion“ (Hinweis, klein) |
| I4:J4 | „alle Zeitangaben:  hh:mm:ss“ |
| A5:C5 / D5:F5 | „Produzent:“ / Produzent |
| G5:H5 / I5:J5 | „Autor / Gestalter:“ / Autor |
| A6:C6 / D6:F6 | „S-Verantwortl./ Redakteur:“ / Redaktion |
| G6:H6 / I6:J6 | „Regisseurin:“ / Regie |
| A7:C7 / D7:F7 | „Für die Richtigkeit des Inhalts:“ / fuerRichtigkeit |
| G7:H7 / I7 | „Abteilung:“ / Abteilung |
| A8:J8 | leerer Rahmen (8 pt hoch) |
| Zeile 9 | Kopf: Nr. · TC IN · TC OUT · LÄNGE · MOTIV / BESCHREIBUNG · QUELLE (F:G) · HERKUNFT · URHEBER / LIZENZGEBER · RECHTEUMFANG |
| B10:C10 / D10 | „Gesamt-Sendelänge:“ / Summe aller Zeilenlängen |
| ab Zeile 11 | je Zeile: Nr. · TC IN · TC OUT · LÄNGE · Beschreibung · Quelle (F:G) · Herkunft (H:I verbunden) · Rechte |

TC IN/OUT in der Liste sind **Sekunden ab Sendungsbeginn** (Sendungs-Start-TC, z. B. 10:00:00:00, wird zu 00:00:00),
Frames abgeschnitten.

**Abnahme Schnittliste:** Projekt mit EDL (V auf Eigendreh, zweite EDL auf ORF-Archiv) → Archiv-Zeilen farbig;
↑ springt 5 s vor; S springt zum nächsten Schnitt und zeigt dessen erstes Bild; OT an einer Stelle, an der
„Anna Huber“ spricht, ergibt „OT Anna Huber“; Export öffnet sich fehlerfrei in Excel mit allen Zellen wie oben.

---

## 13. Werkzeug „Insertliste“

### 13.1 Zweck
Alle Texteinblendungen mit Timecode, zur Kontrolle der Schreibweisen durch die Redaktion; die Redaktion schickt die
Word-Datei korrigiert zurück, die Korrekturen werden übernommen.

### 13.2 Eintrag
`art` (Person, Titel, Ort, Credit) · `tc` (Frames, optional = „Timecode folgt“) · `zeile1` (Name / Titel / Ort) ·
`zeile2` (Funktion / Untertitel / Zusatz) · `bemerkung` · `aenderung` (Änderung der Redaktion, bis „erledigt“).
Dazu je Liste: Film-Start-TC, Bildrate, Länge, **Abspann** (Freitext, eine Zeile je Funktion) mit eigenem TC.

### 13.3 Eingaben aus dem Projekt (automatisch)
1. Film und EDL der aktuellen Fassung (Film-Start-TC = erster Record-In, auf volle Stunde gerundet, wenn ≤ 2 min darüber;
   eine Timecode-Spur im Film hat Vorrang).
2. **Transkript:** jede **benannte** Person (nicht generisch, nicht OFF, nicht „ohne Insert“) wird ein Eintrag „Person“
   mit dem Timecode ihres **ersten Auftritts** (Film-Start-TC + Startzeit des ersten Absatzes). „Name, Funktion“ wird
   in Name und Funktion geteilt. Steht die Person schon in der Liste ohne Timecode, bekommt sie diesen Timecode.
3. **Personen** mit Häkchen „Insert“ stehen immer in der Liste (Bemerkung „aus dem Projekt“, Timecode folgt aus dem
   Transkript oder von Hand). Fehlt die Funktion, kommt sie aus der Personenliste.
4. Kopfdaten aus dem Projekt. Kein Eintrag wird doppelt angelegt (Vergleich des Namens ohne Groß-/Kleinschreibung).

### 13.4 Ansicht
- Links (≥ 380 pt): **Film** mit Timecode-Leiste (−5 s, −1 s, Abspielen, +1 s, +5 s, Tempo-Anzeige, großer TC zum
  Eintippen: TC eingeben + ↩ = Film springt hin). Darunter vier Knöpfe „Neue Person“, „Neuer Titel“, „Neuer Ort“,
  „Neuer Credit“ (⌘1–4) und die Tastenhilfe. Darunter Film-Start-TC und Bildrate.
- Rechts (≥ 480 pt): **Liste**, nach Timecode sortiert, Einträge ohne TC am Ende. Je Zeile: TC (`hh:mm:ss`) · Art-Symbol
  · Zeile 1 fett · Zeile 2 · Bemerkung grau · Änderung der Redaktion orange.
- Neuer Eintrag: Formular (Art, Zeile 1 mit Vorschlägen aus der Personenliste, Zeile 2, Bemerkung) und Knopf
  **„Jetzt erstellen“** = Timecode der aktuellen Filmposition. ⌘T setzt den TC der markierten Zeile auf die Filmposition.
  ⌥⌘T Timecodes aller Einträge verschieben (Dialog: um ± hh:mm:ss:ff).
- **Rückmeldung der Redaktion importieren** (⇧⌘I): korrigierte Word-Datei einlesen; geänderte Namen/Funktionen/Zeiten
  werden übernommen und orange markiert („Redaktion: Name: „Anna Huber“ → „Anna Hubert““), neue Zeilen kommen dazu
  („Neu in der Rückmeldung“), geänderter Abspann wird gemeldet. „Alle Änderungen als erledigt markieren“.

### 13.5 Export (Word)
A4 hoch, Calibri 11. Kopf: „Insertliste“ (16 pt fett), Sendetitel (13 pt fett), Untertitel, dann graue Bezeichnung +
Wert je Zeile für: Produktionsnummer, Folgenummer, Regie, Autor / Gestaltung (wenn ≠ Regie), Redaktion, Produktion
(Firma), 1. Sendedatum, Länge (`M'SS''`), Film-Start-TC. Tabelle mit grauen Linien (#999999):
- ohne Bemerkungen: Spalten (in Twips) 1700 · 1000 · 3460 · 3480 = **Timecode · Art · Name / Titel / Ort · Funktion / Zusatz**
- mit Bemerkungen: 1700 · 900 · 2700 · 2700 · 1640 (+ **Bemerkung**)
Danach „(Abspann ab TC)“ fett und der Abspann. Timecodes `hh:mm:ss`. Diese Tabelle muss die Insertliste beim Import der
Rückmeldung selbst wieder lesen können (TC in Spalte 1, Art in Spalte 2).

**Abnahme Insertliste:** Transkript mit „Anna Huber, Entomologin“ ab 00:09 und Film-Start 10:00:00:00 → Eintrag
„Anna Huber – Entomologin“ mit TC 10:00:09; Person „Eva Neu“ mit Insert-Häkchen im Projekt → steht ohne TC in der
Liste; Rückmeldung mit „Anna Hubert“ → Änderung orange markiert.

---

## 14. Werkzeug „AKM-Liste“ (ORF-Musikaufstellung)

### 14.1 Eingaben aus dem Projekt
EDLs der aktuellen Fassung, **Musikspuren laut Spurbelegung** (ohne Belegung: Vorschlag = Spuren, deren Clips zu ≥ 50 %
Audiodateien sind), Bildrate, Kopfdaten.

### 14.2 Werke bilden
- Schlüssel eines Werks = Clipname ohne Avid-Endungen (`.new.01`, `.sub`) und Audio-Endungen (wav, mp3, aif, aiff, m4a,
  flac …), ohne Kanalzusätze (`_L`, `_R`, ` L`, ` R`, `.A1` …) – wiederholt, bis sich nichts mehr ändert.
- Alle Ereignisse eines Werks auf allen Musikspuren: Intervalle zusammenführen (Stereo-Doppel und Überlappungen zählen
  **einmal**), Gesamtdauer = Summe der zusammengeführten Intervalle. Einsätze = Anzahl Stücke mit Lücke > 0,5 s.
- Sortierung nach erstem Einsatz.
- Felder je Werk: Beitrag/Album, Titel, Interpret, Komponist, Bearbeiter, Textautor, Verlag/Label, Musikvideo (x),
  Live (x), Herkunft je Feld, „nicht in die Liste“ (z. B. Geräusche), Bibliothek + Track-ID (aus dem Dateinamen
  erkannt, z. B. Universal Production Music), gelöscht (wiederherstellbar).
- Angaben bleiben über Fassungen erhalten (Schlüssel gleich = gleiches Werk).
- Titelvorschlag aus dem Dateinamen: `_` → Leerzeichen, führende Nummer weg. Rollen (Interpret/Komponist) werden nie geraten.

### 14.3 Recherche (MusicBrainz)
Nur für veröffentlichte Musik (keine Bibliotheksmusik), nur wenn Komponist oder Verlag fehlt, nur nach Bestätigung.
Eine Abfrage mit Album/Titel + Komponist, Verlag, Label. Kandidaten werden zur Auswahl angezeigt, eigene Eingaben werden
nie überschrieben. User-Agent `FuFFSuite/<Version>`; höchstens eine Anfrage pro Sekunde. Buttons für eine Websuche
(Discogs, Google) mit dem Titel.

### 14.4 Ansicht
Links Liste der Werke (Titel, Dauer `m:ss`, Einsätze, Warnsymbol bei offenen Pflichtangaben), rechts Formular des
gewählten Werks mit Herkunft je Feld, Liste der Clipnamen und Einsätze. Oben: Spuren-Knopf (Auswahl der Musikspuren mit
Beispielen), „Recherche“, „Exportieren“.

### 14.5 Export (Vorlage `Resources/ORF_AKMliste_Vorlage.xlsx`, Blatt „Musikaufstellung“)
Die Vorlage des ORF wird geöffnet, ausgefüllt und neu gespeichert (Formate und Formeln bleiben).

| Zelle | Inhalt |
|---|---|
| AS1 | Verfassercode |
| AS2 | Nummer |
| H3 | Produktionsnummer |
| U3 | Folgenummer |
| H4 | Sendetitel |
| H5 | Untertitel |
| H7 | Regie |
| H8 | Redaktion |
| H9 | Regieassistenz |
| K11 | Für die Richtigkeit |
| K12 | Firma |
| AH12 | Telefon |
| AR4 / AR5 / AU5 | Sendedatum 1 / Zeit von / bis |
| AR7 / AR8 / AU8 | Sendedatum 2 / Zeit von / bis |
| AR10 | Sendebereich |
| AD3 / AD4 | „x“ bei Aufzeichnung / „x“ bei Live |

Werke ab **Zeile 15**, vorformatiert bis **Zeile 63** (49 Zeilen); mehr Werke: Zeile 63 samt Format kopieren und anhängen.
Je Werk: A Beitrag/Album · G Titel · M Interpret · S Komponist · Y Bearbeiter · AE Textautor · AK Verlag/Label ·
AQ „x“ Musikvideo · AR „x“ Live · AS volle Minuten (Zahl, leer wenn < 60 s) · AU Sekunden (Zahl).
Druck: Zeile 14 wiederholt sich. Werke mit „nicht in die Liste“ oder „gelöscht“ werden nicht exportiert.

**Abnahme AKM:** EDL mit „Donauwalzer.wav“ auf A5 und A6 (Stereo, je 0:42) und noch einmal 0:15 → ein Werk, 0:57,
2 Einsätze; Export: AS15 leer, AU15 = 57.

---

## 15. Werkzeug „Dialogliste“ (Text- und Dialogliste)

### 15.1 Eingaben aus dem Projekt
Transkript (bei jeder Korrektur neu), EDLs, Spurbelegung (Sprecher-Spuren = OFF-Text-Spuren), Kopfdaten, Personen,
Inserts der Insertliste (Name + Funktion + TC).

### 15.2 Blöcke bilden
- Ein **Block** = zusammenhängende Rede einer Stimme. Ein Bildschnitt beginnt keinen neuen Block. Jeder Absatz der
  Transkription bleibt ein eigener Block, außer ein Satz wurde mitten drin geteilt (Lücke ≤ 1 s und vorheriger Text endet
  nicht mit . ! ? … oder Anführungszeichen) – dann zusammenfügen.
- **Art je Block:** OFF-Text oder O-Ton. Reihenfolge der Entscheidung:
  1. Zuordnung der Stimme von Hand (OFF-Text / Person / Unbekannt);
  2. Stimme in der Transkription als OFF benannt („Sprecher“, „Off Stimme“);
  3. Stimme einer erkannten Person → O-Ton;
  4. Anteil der Stimme auf den Sprecher-Spuren der EDL: ≥ 60 % → OFF, ≤ 20 % → O-Ton, sonst je Zeile ≥ 50 % → OFF.
- **Name beim O-Ton:** Zuordnung von Hand; sonst Name aus der Transkription; sonst eindeutige Einblendung (Insert mit
  TC oder Bauchbinden-Clip in der EDL) während der Rede; sonst leer (nie raten). „ohne Insert“ → bewusst ohne Namen.
- **Fremdsprache:** Sprache des Blocks lokal erkennen (Apple NaturalLanguage); ist sie sicher nicht Deutsch → fremd;
  Übersetzung aus einem zweiten CSV mit gleichen Zeiten (Übersetzung aus der Transkription).
- **Stimmen:** je OFF-Stimme ein Name der Sprecherin/des Sprechers; je fremdsprachiger Person eine **Overvoice**.

### 15.3 Ansicht
Tabelle der Blöcke (Zeit `MM:SS` ab Filmbeginn · Art · Name/Funktion · Text), rechts Detail des Blocks mit Herkunft
jeder Angabe und Änderungsfeldern (Art, Name, Funktion, Text, fremd, Übersetzung; „zurücksetzen“). Mehrfachauswahl
ändert alle markierten. Dialog **„Personen zuordnen“**: je Stimme Dauer, Beispielsätze, Vorschlag mit Quelle,
Zuordnung (Automatisch / OFF-Text / Unbekannt / Person aus der Personenliste / eigener Name) und Feld
„Sprecher/in“ bzw. „Overvoice“ mit Farbpunkt. Hinweise oben (z. B. „Noch kein OFF-Text: …“).

### 15.4 Export (Word)
A4 hoch, Ränder 2 cm, Calibri 12. Kopf: Sendetitel fett, Untertitel, „Text & Dialogliste“, „Produktionsnummer: …“,
„Autor: …“, „Regie: …“ (wenn ≠ Autor), „OFF-Text: …“ (Sprecher), „Länge Doku: M'SS''“.
Bei ≥ 2 Stimmen oder einer Overvoice: Zeile **„Stimmen:“** mit jedem Namen fett, **dezent hinterlegt** in seiner Farbe,
dahinter „(OFF)“ bzw. „(Overvoice)“.
Tabelle, Linien schwarz 0,5 pt, Spalten 2662 · 6959 Twips, Zeilen nicht über Seiten teilen:
- **links:** Zeit `MM:SS`; bei O-Ton darunter Name und Funktion (ohne Person: Stimme aus der Transkription); bei OFF-Text
  mit Namen darunter der Name der Sprecherin fett; bei Overvoice zusätzlich „OV: Name“.
- **rechts:** OFF-Text **fett**; O-Ton *kursiv*; fremdsprachiger O-Ton: Original *kursiv*, darunter die Übersetzung
  normal („[Übersetzung fehlt]“, wenn leer).
- **Farben (Hintergrund, Schrift bleibt schwarz):** feste Reihenfolge nach erstem Auftreten der Stimme:
  Blau #DCE9F8, Rot #F8DEDE, Grün #DFF1E0, Lila #ECE0F5, Orange #FCE8D4, Türkis #D9F0F2, Braun #EEE6DF, Rosa #F8DFEC.
  OFF-Text: ganze rechte Zelle hinterlegt; Overvoice: nur der Übersetzungsabsatz.

**Abnahme Dialogliste:** Transkript mit Sprecher 1 (OFF), Anna Huber, John Smith (englisch, Übersetzung vorhanden);
OFF-Stimme „Maria Muster“, Overvoice für John Smith „Max Stimme“ → Block 1 links „00:00 / Maria Muster“, rechte Zelle
blau hinterlegt, fett; John-Smith-Block: Übersetzung rot hinterlegt, links „OV: Max Stimme“; Legende vorhanden.

---

## 16. Prüfansicht und zentraler Export

### 16.1 Exportieren (⌘E)
Fenster „Exportieren“ mit: **Listen** (Häkchen: Schnittliste, Insertliste, AKM-Liste, Dialogliste) · **Fassung**
(Standard: aktuelle) · **Sender** (1.0: nur ORF) · **Speicherort** (Standard: `Export/` im Projekt).
Dateiname: `Titel_Liste_Sender_Fassung_vNN.endung`, z. B. `Die-Inventur_Schnittliste_ORF_Abnahme_v03.xlsx`
(Titel und Fassung wie Ordnernamen umgewandelt; `NN` zählt je Liste **und** Sender hoch, ab 01).
Nach dem Export: Eintrag im Export-Verlauf, Datei im Finder zeigen.

### 16.2 Prüfansicht (vor jedem Export)
Liste der offenen Punkte je Liste, jeweils mit Knopf „Hinspringen“:
- Pflichtfeld des Senders leer (Sendetitel, Produktionsnummer, Regie, Redaktion)
- Person ohne Funktion (auf der betreffenden Liste)
- Insert ohne Timecode
- Musikwerk ohne Titel, Interpret oder Komponist
- Schnittliste-Zeile ohne Beschreibung
- Dialogliste-Block mit offenem Namen
Knöpfe: **„Trotzdem exportieren“** · **„Erst ergänzen“**.

### 16.3 Export-Verlauf
In der Projektansicht: Tabelle Liste · Fassung · Version · Datum · Datei (Klick = im Finder zeigen).

### 16.4 Kommandozeile (für automatische Tests, keine Oberfläche)
```
FuFFSuite projekt --selbsttest --ordner <tmp> --edl a.edl --edl2 b.edl --transkript t.csv
FuFFSuite akm --cli --edl x.edl --tracks A5,A6 --rate 25 --produktion p.fuffprod --out akm.xlsx
FuFFSuite insertliste --cli --produktion p.fuffprod --edl x.edl --transkript t.csv --person "1:05|Erika Beispiel||" --out ins.docx
FuFFSuite dialogliste --cli --transkript t.csv --edl x.edl --offtext "Sprecher 1=Maria Muster" --overvoice "Sprecher 3=Max Stimme" --out dl.docx
```
Rückgabewert 0 = in Ordnung. Die Tests in `Tests/` prüfen die erzeugten Dateien mit Python (openpyxl, python-docx).

---

## 17. Meilensteine (Reihenfolge der Umsetzung)

| # | Meilenstein | fertig, wenn |
|---|---|---|
| 1 | Grundgerüst: Package, App-Fenster, Werkzeugleiste mit sechs leeren Werkzeugen, Build-Skript, CI | App startet, Werkzeuge wechseln mit ⌃⌘1–6 |
| 2 | FuFFCore: Projektmodell, Projektordner, Produktionsdaten, EDL-Leser, Timecode, CSV, Selbsttest | `projekt --selbsttest` grün (anlegen, Personen-Vorbelegung, errechnete Kopffelder, EDL kopieren, Spuren, Spurvorschläge, Export-Dateinamen, Speichern/Öffnen gleich, neueres Format abgelehnt) |
| 3 | Startbildschirm und Werkzeug Projekt (Kapitel 8.1, 10) | Abnahme Projekt |
| 4 | Gemeinsamer Filmplayer (Kapitel 9) | Tasten und bildgenaues Springen funktionieren in der Projekt-Vorschau und einem Test-Werkzeug |
| 5 | Transkription (Kapitel 11) | Abnahme Transkription |
| 6 | Insertliste (Kapitel 13) | Abnahme Insertliste, CLI-Test |
| 7 | Schnittliste (Kapitel 12) | Abnahme Schnittliste |
| 8 | AKM-Liste (Kapitel 14) | Abnahme AKM, CLI-Test |
| 9 | Dialogliste (Kapitel 15) | Abnahme Dialogliste, CLI-Test |
| 10 | Prüfansicht und zentraler Export (Kapitel 16) | Export aller vier Listen in einem Schritt, Verlauf mit Versionen |

---

## 18. Nicht in Version 1.0

- Umwandlung/Proxys (eigene App „FuFF Convert“).
- Andere Sender als ORF (später: Sender-Profile aus Vorlagen).
- Getrennte Tonspuren aus dem Film lesen.
- Musikerkennung per ShazamKit (braucht Apple-Entwicklerkonto).
- Stabliste und Abspann als Export (Daten werden aber schon gespeichert).
- Team-Zugänge, Web, Dispo, Finanzen (das ist die spätere „FuFF Tools for Producers“).

---

## 19. Aussehen und Ton

- Hell und Dunkel nach System. Akzentfarbe System-Blau; Werkzeugfarben nur in Werkzeugleiste und Symbolen.
- Schrift: System (SF Pro); Zahlen in Tabellen und Timecodes mit festen Ziffernbreiten (`monospacedDigit`).
- Abstände: 8-pt-Raster; Gruppen in `GroupBox`; Formulare ausgerichtet (Bezeichnungen rechtsbündig).
- Jede Liste hat einen leeren Zustand mit einem Satz, was zu tun ist, und **einem** Knopf
  (z. B. „Noch keine EDL im Projekt. Unter „Projekt“ eine Fassung hinzufügen.“ → Knopf „Zum Projekt“).
- Fehlermeldungen: was passiert ist + was zu tun ist, z. B. „Die EDL „film.edl“ enthält keine Ereignisse. Ist das eine
  CMX3600-EDL? In Premiere: Datei › Exportieren › EDL.“
- Tooltips (`help`) an jedem Knopf, mit Tastenkürzel in Klammern.

---

## 20. Testdaten (sollten im Repo unter `Tests/` liegen)

- `test.edl`: 4 Bildereignisse auf V (Clips `BB HUBER`, `NATURHIS_001`, `IV_HUBER_01`, `SCHLUSS.PSD`), Ton auf A1 (Interview)
  und A3 (`SPRECHER_TAKE_01.WAV`), Start 10:00:00:00, 25 B/s.
- `musik.edl`: Musik auf A5/A6 als Stereopaar, ein Werk zweimal verwendet, ein Bibliotheks-Track `UPM_BED123_04.wav`.
- `transkript.csv`: Sprecher 1 (OFF), „Anna Huber, Entomologin“, Sprecher 3 (englisch), Sprecher 4 (unbenannt).
- `uebersetzung.csv`: gleiche Zeiten, deutsche Übersetzung.
- `produktion_test.fuffprod`: alle Felder gefüllt (erfundene Werte).
Alle Namen in Testdaten sind erfunden.
