# FuFF Tools for Directors – Konzept

Stand: 8. Dezember 2026 · Grundlage für alle weiteren Programmieraufträge

Dieses Repo (Zweig `main`) ist die **FuFF Tools for Directors**: die Mac-App für Gestaltung, Redaktion und Regie.
Die **FuFF Tools for Producers** (Web, Team-Zugänge, Rollen, Dispo) ist ein eigenes, späteres Vorhaben; ihr Entwurf liegt im Zweig `producers`.
Beide sollen später dasselbe Projektdatenformat verstehen.

**Leitregel (aus den Grundsätzen vom 2. Dezember):** Jede Information wird genau einmal erfasst. Listen sind daraus errechnete Ansichten.

## Ziel

Aus sechs zusammengeklebten Einzel-Apps wird **ein** einfaches, logisch aufgebautes Programm.
Man arbeitet nicht mehr „in einem Werkzeug“, sondern **in einem Projekt** (ein Film oder eine Folge).
Alles, was mehrere Listen brauchen, wird **einmal** eingegeben.

**Zielgruppe 1.0:** Gestaltung, Redaktion, Regie.
**Später:** FuFF Tools for Producers, für Produktionsfirmen.

## Was in FuFF Tools gehört – und was nicht

| Werkzeug | Entscheidung |
|---|---|
| Schnittliste | bleibt in FuFF Tools |
| Insertliste | bleibt in FuFF Tools |
| AKM-Liste | bleibt in FuFF Tools |
| Dialogliste | bleibt in FuFF Tools |
| Transkription | **bleibt in FuFF Tools** (geändert am 17.12.): nimmt den Film aus dem Projekt, das fertige Transkript geht automatisch ins Projekt, Sprecher werden aus der Personenliste gewählt. Neu: mehrere Dateien hintereinander als *ein* Transkript (z. B. die 512-MB-Teile eines Rekorders) |
| Umwandlung (FuFF Convert) | **eigene App**, z. B. für Proxys |

FuFF Tools liest **nur das CSV aus FuFF Transcribe** (Start; Ende; Sprecher; Text). Andere Transkriptformate werden nicht unterstützt.

## FuFF Tools 1.0

### 1. Projektstart
- Beim Start: **Neues Projekt**, **Projekt öffnen**, **Zuletzt verwendet**.
- Ohne Projekt keine Listen.
- Jedes Projekt beginnt frisch. Alte .fuffprod-Dateien werden **nicht** übernommen.
- Firmenangaben (Firma, Telefon, Verfassercode, Abteilung) stehen in den Einstellungen und werden bei jedem neuen Projekt vorausgefüllt.

### 2. Projektdaten (einmal pro Projekt)
Sendetitel, Untertitel, Produktionsnummer des Senders, Folge, Materialnummer, Produktionsart, Sendedatum/-zeit, Sendebereich, Redaktion usw.
Jedes Feld wird einmal eingegeben, und alle Listen lesen es von dort.

### 3. Personen
Jede Person hat:
- **Name**
- **Rolle:** Protagonist/in (vor der Kamera) oder Team (hinter der Kamera)
- **Funktion:** z. B. Regie, Kamera, Ton, Schnitt, Sprecher/in, Bürgermeisterin …
- **Häkchen**, wo sie erscheint: Insert, Abspann, Dialogliste, AKM-Liste, Schnittliste …

Die **Funktion setzt die Häkchen vor** (Kamera → Abspann; Regie → Abspann, AKM, Schnittliste; Protagonist/in → Insert, Dialogliste). Jedes Häkchen bleibt von Hand änderbar.
Rolle, Funktion und Abspann-Häkchen werden schon in 1.0 gespeichert, damit die Stabliste in 2.0 nur ein zusätzlicher Export ist.

### 4. Projektordner und Projektdateien
Ein Projekt ist **ein Ordner**, der alles enthält, was die Listen brauchen. Er bleibt vollständig, auch wenn Originale verschoben werden, und lässt sich weitergeben.
- **EDL** und **Transkript** (CSV aus FuFF Transcribe) werden beim Hinzufügen **in den Projektordner kopiert**.
- **Film:** wird nur **verknüpft**, egal wo er liegt und in welchem Format. FuFF Tools muss nur darauf zugreifen können. Wer will, legt ihn selbst in den Projektordner. Findet FuFF Tools den Film nicht mehr, bietet sie an, ihn neu zu verknüpfen.
- Unterordner für Exporte; der Export-Verlauf liegt im Projekt.

### 5. Fassungen
- Mehrere Fassungen pro Projekt, z. B. Rohschnitt, Abnahme, Sendefassung
- Jede Fassung hat ihre eigene **EDL** (CMX3600)
- Eine Fassung ist jeweils die **aktuelle**, mit der alle Listen arbeiten

### 6. Spurbelegung
- Beim EDL-Import zeigt FuFF Tools die **belegten Spuren** mit der Anzahl der Clips und Beispiel-Clipnamen.
- Pro Spur wählst du eine Kategorie aus:
  - Bild: Eigendreh, ORF-Archiv, Stock, Inserts
  - Ton: Interview, Atmo, Sprecher (Scratch), Sprecher (final), Musik
  - außerdem: Sonstiges, ignorieren
- Mehrere Spuren dürfen dieselbe Kategorie haben.
- Die Zuordnung erfolgt von Hand, weil EDLs keine Spurnamen enthalten. Das gilt für Avid, Premiere und Resolve gleich.
- FuFF Tools macht Vorschläge anhand der Clipnamen.
- Die Belegung wird bei der nächsten Fassung übernommen und muss nur bestätigt werden.

So nutzen die Listen die Spurbelegung:
- **AKM-Liste:** nimmt automatisch die Musikspuren
- **Schnittliste:** erkennt Archiv und Stock und markiert sie farbig
- **Insertliste:** gleicht provisorische Inserts (z. B. V4) mit der Liste ab und zeigt fehlende Inserts oder Abweichungen
- **Dialogliste:** unterscheidet O-Ton und Sprechertext

### 7. Prüfansicht vor dem Export
Vor jedem Export zeigt FuFF Tools, was fehlt oder unklar ist, zum Beispiel:
- Person ohne Funktion
- Musiktitel ohne Interpret
- Insert ohne Timecode
- Pflichtfeld des Senders leer

Danach entscheidest du: trotzdem exportieren oder erst ergänzen.

### 8. Zentraler Export
Ein Fenster „Exportieren“ mit:
- **Liste(n):** eine oder mehrere
- **Fassung**
- **Sender:** in 1.0 nur ORF
- **Speicherort:** standardmäßig ein Export-Ordner im Projekt

**Dateiname:** `Titel_Liste_Sender_Fassung_v03.xlsx`. Die Versionsnummer zählt pro Liste automatisch hoch.
**Export-Verlauf** im Projekt: was, wann, welche Fassung und welche Version exportiert wurde.

## Ausbau nach 1.0 (1.x)

- **Apple-Entwickler-Account:** Die App wird signiert und notarisiert, die Warnung beim ersten Start entfällt. Das automatische Bauen auf GitHub wird darauf umgestellt.
- **Sender-Profile:** Vorlage eines Senders (Excel/Word) importieren und einmal zuordnen, welches Feld in welches Kästchen kommt. FuFF Tools macht dabei Vorschläge. Das Profil wird gespeichert und ist weitergebbar (z. B. „BR – Schnittliste“). Entwickelt wird das an echten Vorlagen, die Flo sammelt.
- **Film mit mehreren Tonspuren:** Getrennte Tonspuren im Film (.mov) lesen, analog zur Spurbelegung. Voraussetzung: Der Cutter exportiert die Spuren getrennt und nicht als Stereo-Mix.
- **Musikerkennung (ShazamKit) für die AKM-Liste:** Braucht den Entwickler-Account. Erkennt vor allem kommerzielle Musik, bei Library-Musik (APM u. Ä.) nur eingeschränkt. Am besten zusammen mit getrennten Musikspuren.

## Später: FuFF Tools for Producers

- Reihen mit mehreren Folgen (z. B. vorausgefüllte Regie, Firma)
- **Stabliste** als Export für Förderstellen (die Daten liegen schon ab 1.0 vor)
- Abspann-Export

## Technische Leitlinien für die Umsetzung

- **Ein gemeinsames Projektmodell** in `FuFFCore` (Projektdaten, Personen, Dateien, Fassungen, Spurbelegung, Export-Verlauf). Die Werkzeuge lesen daraus und speichern nur ihre eigenen Listendaten.
- **Doppelten Code zusammenführen:** Filmplayer, Transkript-Einlesen, Produktionsdaten-Fenster, Word-Export, EDL und Timecode (die Schnittliste hat eigene Kopien) wandern nach `FuFFCore`.
- **Kleine Schritte:** Jeder Auftrag ist einzeln baubar und testbar, und die bestehenden Selbsttests bleiben grün.

## Umsetzungsplan (Stand 17.12.)

Erledigt:
1. Projektmodell in `FuFFCore` mit Selbsttest
2. Startbildschirm, Projektfenster mit Projektdaten und Personen
3. Projekt: Film verknüpfen, Fassungen mit EDL (Ziehen oder Auswählen), Spurbelegung mit Vorschlägen, Transkript
4. Transkription: laufende Anzeige mit „läuft seit …“ statt 100 %, solange die Dauer unbekannt ist
5. Transkription im Projekt: „Film aus dem Projekt transkribieren“, das Transkript geht als CSV automatisch ins Projekt (und nach jeder Korrektur erneut), Sprechernamen aus der Personenliste; mehrere Teile einer Aufnahme als *ein* Transkript (⌥⌘O)

Als Nächstes, je Werkzeug ein Schritt. Jedes Werkzeug nimmt aus dem Projekt, was es braucht, und zeigt **keine eigenen Projektdaten mehr**:

| Werkzeug | nimmt aus dem Projekt |
|---|---|
| Transkription | Film; Ergebnis → Transkript im Projekt; Sprechernamen aus den Personen |
| Insertliste | Film, EDL, Transkript; Personen (Insert ✓) zur Auswahl beim neuen Insert |
| Schnittliste | Film und EDL; Sichten mit In/Out, von Schnitt zu Schnitt springen; Kopfdaten aus dem Projekt |
| AKM-Liste | EDL und Musikspuren laut Spurbelegung; Kopfdaten aus dem Projekt |
| Dialogliste | Transkript, EDL, Spurbelegung (O-Ton/Sprecher); Personen |

