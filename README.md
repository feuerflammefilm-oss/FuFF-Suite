# FuFF Tools

Alle FuFF-Werkzeuge für Filmproduktion in **einer** Mac-App. Man arbeitet in einem **Projekt** (ein Film):
Beim Start „Neues Projekt“ (⌘N) oder „Projekt öffnen“ (⌘O). Projektdaten und Personen werden einmal erfasst.
Links in der Werkzeugleiste wählt man das Werkzeug (oder mit ⌃⌘1 … ⌃⌘7), die Menüs passen sich an.
Wohin die Reise geht: [KONZEPT.md](KONZEPT.md).

| | Werkzeug | Was es macht |
|---|---|---|
| ⌃⌘1 | **Projekt** | Projektdaten und Personen (Rolle, Funktion, Häkchen je Liste); Projektordner mit EDL, Transkript, Export |
| ⌃⌘2 | **Transkription** (FuFF Transcribe) | Audio und Video lokal transkribieren (Whisper), Sprecher erkennen, Untertitel, Übersetzung |
| ⌃⌘3 | **Umwandlung** (FuFF Convert) | Audio und Video konvertieren (FFmpeg), Proxys, Presets, Warteschlange |
| ⌃⌘4 | **Schnittliste** | Aus der EDL die ORF-Ausschnitt-Erfassung (Excel); J K L, von Schnitt zu Schnitt springen |
| ⌃⌘5 | **Insertliste** | Namens-, Titel- und Ortseinblendungen mit Timecode (Word), Rückmeldung der Redaktion |
| ⌃⌘6 | **AKM-Liste** | Aus der EDL die ORF-Musikaufstellung (Excel), Recherche über MusicBrainz |
| ⌃⌘7 | **Dialogliste** | Text- und Dialogliste (Word); OFF fett, O-Ton kursiv, Sprecher/innen und Overvoice farbig hinterlegt |

Voraussetzung: macOS 14 (Sonoma) oder neuer, Apple Silicon oder Intel.
Zwei Funktionen von Transcribe hängen an neueren Apple-Diensten und erscheinen erst dort:
**Übersetzen** ab macOS 15 (Sequoia), **Zusammenfassen** ab macOS 26 (Tahoe) mit Apple Intelligence.
Transkribieren auf Intel-Macs geht, ist aber deutlich langsamer als auf Apple Silicon.

## Installieren

FuFF Tools ist gratis. Es kommt von [Feuer und Flamme Film](https://github.com/feuerflammefilm-oss).

1. Unter **Releases** die neueste Version öffnen, zurzeit **FuFF Tools 0.9.1**, und `FuFF-Tools-0.9.1.zip` herunterladen.
2. Entpacken und **FuFF Tools.app** in **Programme** ziehen.
3. Beim ersten Start meldet macOS, dass die App nicht von einem verifizierten Entwickler stammt.
   **Fertig** klicken, dann **Systemeinstellungen → Datenschutz & Sicherheit** ganz nach unten scrollen,
   bei FuFF Tools **„Dennoch öffnen“** klicken und bestätigen. Das ist nur einmal nötig.

Das Release **„latest“** ist der laufende Entwicklungsstand: neuer, aber ungeprüft.

Transkripte, Sicherungen und gemerkte Daten liegen weiter an denselben Stellen wie bei den Einzel-Apps
(`~/Library/Application Support/…`), FuFF Tools findet sie also wieder.

## Aufbau

```
Sources/
  FuFFSuite/          die App: Fenster, Werkzeugleiste, Menüs
  TranscribeTool/     FuFF Transcribe   (WhisperKit, SpeakerKit)
  ConvertTool/        FuFF Convert      (FFmpeg liegt im App-Paket)
  SchnittlisteTool/   FuFF Schnittliste
  InsertlisteTool/    FuFF Insertliste
  DialoglisteTool/    FuFF Dialogliste
  FuFFCore/           gemeinsam: EDL, Bildraten, Timecode, Produktionsdaten
  AKMListeTool/       FuFF AKM-Liste    (ORF-Vorlage liegt im App-Paket)
Resources/            Info.plist, App-Icon, Logo, Werkzeug-Symbole, ORF-Vorlage
Design/               Skripte, mit denen Symbole und App-Icon gezeichnet wurden
Tests/                Testdaten und Prüfskripte für die Selbsttests beim Bauen
```

Jedes Werkzeug ist eine eigene Bibliothek mit einer kleinen `Module.swift`: Sie liefert die Ansicht und die
Menüeinträge an FuFF Tools.

## Bauen

Jeder Push baut die App per GitHub Actions (`scripts/build_app.sh`) und prüft sie mit Selbsttests
(AKM-Liste, Insertliste und Dialogliste über die Kommandozeile). Der Stand auf `main` wird als Release „latest“ veröffentlicht.

Kommandozeile der fertigen App (für die Tests):

```
"FuFF Tools.app/Contents/MacOS/FuFFSuite" akm --cli --edl film.edl --tracks A1,A2 --out akm.xlsx
"FuFF Tools.app/Contents/MacOS/FuFFSuite" insertliste --cli --projekt liste.fuffinsert --out liste.docx
```
