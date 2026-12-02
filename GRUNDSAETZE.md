# FuFF Suite – Grundsätze

Die FuFF Suite begleitet einen Film von der **Idee** bis zur **Abgabe beim Sender** – mit allen Listen,
die dort verlangt werden. Sie wird von Grund auf neu gebaut. Jede Zeile Code muss sich an diesen
Grundsätzen messen lassen; was keinem davon dient, wird nicht gebaut.

Die einzelnen Werkzeuge der Version 1.5 (Transcribe, Convert, Schnittliste, Insertliste, AKM-Liste,
Dialogliste) liegen im Branch `v1.5`.

---

## Regel 1: Einmal erfassen, überall gültig

- Jede Information wird **genau einmal** gespeichert: ein Name, ein Ort, eine EDL-Fassung, ein Musiktitel.
- Listen speichern nichts Eigenes. Sie sind **Ansichten**, die aus den Einträgen errechnet werden:
  Insertliste, Dialogliste, Schnittliste, AKM-Liste, Dispo, Tagesbericht.
- Was eine Ansicht nicht errechnen kann, wird als **Ergänzung am Eintrag** gespeichert, nie in der Liste
  (z. B. die von der Redaktion korrigierte Schreibweise). So geht beim Neuberechnen nichts verloren.
- Wer einen Protagonisten anlegt – ob bei der Recherche, in der Dispo oder im Tagesbericht –, findet ihn
  ab da in jeder Liste wieder.

## Regel 2: Dynamisch – fixe Termine beenden Stränge

- Kalenderdaten sind die Ausnahme. Was zählt, ist **Reihenfolge und Stand** (offen · läuft · erledigt).
- Ein **Strang** beginnt, wenn seine Bedingung erfüllt ist
  (die Insertliste lebt ab der Recherche, die Schnittliste ab dem ersten Rohschnitt mit EDL).
- Ein Strang endet an einem **Ereignis** („nach der Rohschnittabnahme“) oder an einem **fixen Termin**
  (die Abgabe beendet alle Listen-Stränge).
- Ohne fixen Termin bleibt ein Strang offen und darf sich verschieben. Ist ein Termin fix, rechnet die
  Suite rückwärts: was muss spätestens wann fertig sein – und warnt, wenn es eng wird.
- Die Reihenfolge ist nicht vorgeschrieben: gedreht werden darf auch vor der Finanzierung.

---

## Begriffe

| Begriff | Bedeutung |
|---|---|
| **Projekt** | ein Film: Doku, Beitrag, Serie |
| **Eintrag** | eine Information, einmal erfasst: Person, Ort, Musik, Dokument, Geld, Termin |
| **Dokument** | Datei mit Versionen (Konzept, Kalkulation, EDL, Transkript); immer gilt die neueste, alle älteren bleiben abrufbar |
| **Ereignis** | Punkt (Abnahme, Rate), Spanne (Dreh, Schnitt) oder Zustand ab einem Moment („finanziert“) |
| **Termin** | ein Ereignis mit festem Tag – beendet Stränge |
| **Strang** | eine Linie mit Anfangsbedingung und Ende (Ereignis oder Termin) |
| **Ansicht** | aus Einträgen errechnete Liste oder Formular |
| **Blickwinkel** | die Suite aus Sicht einer Rolle: Regie, Produktion, Assistenz, Kamera, Schnitt |

Jeder Eintrag trägt seine **Herkunft** (von Hand · aus EDL vN · aus Transkript · vermutet) und wer ihn wann
geändert hat.

## Der Bogen

Am Anfang wird viel erfasst, zum Ende hin bleibt immer weniger zu tun – weil die Listen unterwegs
schon entstanden sind. Die Arbeitskurve steigt nach der Idee steil an und flacht zur Abgabe ab.
Ist am Ende viel zu tun, ist Regel 1 verletzt worden.

## Aufbau

- **Web als Zentrum:** das Projekt lebt auf einem Server; jede Person im Team hat einen Zugang im Browser,
  ihre Rolle bestimmt, was sie sieht und ändert.
- **Kleine Web-Apps je Blickwinkel:** z. B. Dispo für die Assistenz, Tagesbericht am Handy für die Kamera,
  EDL-Upload für den Schnitt.
- **Mac-Werkstatt für das Schwere:** Transkribieren und Konvertieren laufen lokal am Mac; ins Projekt
  geht nur das Ergebnis (Transkript, EDL), nie die Filmdateien.

## Zeit intern

- Zeit wird exakt als Bruch gerechnet (Bild / Bildrate), Timecode ist nur Anzeige und Export.
- Jede Zeitangabe nennt ihren Nullpunkt: Film, Quelle oder Band.
- Eine Spur je Stimme; Overvoice und Übersetzung sind eigene Spuren.

Hintergrund und Quellen: [docs/Recherche – Zeit in den Sprachen der Welt.md](docs/Recherche%20%E2%80%93%20Zeit%20in%20den%20Sprachen%20der%20Welt.md)

Klickbarer Entwurf der Oberfläche: https://claude.ai/artifact/17qjX1WiJ1in2FFpBRCkzE
