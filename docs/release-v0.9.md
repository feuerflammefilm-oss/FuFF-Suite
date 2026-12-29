**Gratis-Testversion von Feuer und Flamme Film.** Ausprobieren, weitergeben, verwenden.

FuFF Tools ist eine Mac-App für die Abgabe von Dokumentarfilmen beim ORF: Man erfasst jede Angabe einmal im Projekt, und alle Listen, die davon abhängen, bleiben automatisch auf demselben Stand.

| Werkzeug | Was es macht |
|---|---|
| **Projekt** | Projektdaten und Personen, einmal erfasst, für alle Listen |
| **Transkription** | Audio und Video lokal transkribieren (Whisper), Sprecher erkennen, Timecode aus dem Bild auslesen, Untertitel |
| **Umwandlung** | Audio und Video umwandeln (FFmpeg), Proxys, Warteschlange |
| **Schnittliste** | Aus der EDL die ORF-Ausschnitt-Erfassung (Excel) |
| **Insertliste** | Namens-, Titel- und Ortseinblendungen mit Timecode (Word) |
| **AKM-Liste** | Aus der EDL die ORF-Musikaufstellung (Excel), Recherche über MusicBrainz |
| **Dialogliste** | Text- und Dialogliste (Word) |

Alles läuft auf dem eigenen Mac. Transkripte und Projekte verlassen den Rechner nicht.

## Installieren

1. `FuFF-Tools-0.9.zip` unten herunterladen und entpacken.
2. **FuFF Tools.app** in den Ordner **Programme** ziehen.
3. Beim ersten Start meldet macOS, dass die App nicht von einem verifizierten Entwickler stammt. **Fertig** klicken, dann **Systemeinstellungen → Datenschutz & Sicherheit** ganz nach unten scrollen und bei FuFF Tools **„Dennoch öffnen“** klicken. Das ist nur einmal nötig.

Läuft ab macOS 14 (Sonoma) auf Apple Silicon und Intel. Transkribieren geht auf Apple Silicon deutlich schneller. Übersetzen braucht macOS 15, Zusammenfassen macOS 26 mit Apple Intelligence.

## Testversion

0.9 heißt: Es funktioniert, ist aber noch nicht in jeder Ecke ausprobiert. Fehler und Wünsche gern als [Issue](https://github.com/feuerflammefilm-oss/FuFF-Suite/issues) melden.

---
FuFF Tools enthält [FFmpeg](https://ffmpeg.org) (Builds von [ffmpeg.martin-riedl.de](https://ffmpeg.martin-riedl.de)) und [WhisperKit](https://github.com/argmaxinc/WhisperKit).
