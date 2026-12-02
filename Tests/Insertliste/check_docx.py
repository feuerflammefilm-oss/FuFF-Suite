"""Prüft die exportierte Insertliste (Word). Aufruf: python3 check_docx.py liste.docx"""
import sys
import docx

d = docx.Document(sys.argv[1])
text = "\n".join(p.text for p in d.paragraphs)
print(text)
fehler = []
for soll in ["Insertliste", "Die Inventur", "Produktionsnummer: 00/TEST/001", "Film-Start-TC: 10:00:00"]:
    if soll not in text:
        fehler.append(f"Kopf: „{soll}“ fehlt")

if "(Abspann ab 10:01:30)" not in text:
    fehler.append("Abspann-Überschrift fehlt")
ab = [[c.text for c in r.cells] for r in d.tables[1].rows] if len(d.tables) > 1 else []
print(ab)
if ab != [["Kamera", "Kim Beispiel, Alex Test"], ["Ton", "Sam Muster"], ["Redaktion ORF", "Maria Muster"]]:
    fehler.append(f"Abspann-Tabelle stimmt nicht: {ab}")

t = d.tables[0]
rows = [[c.text for c in r.cells] for r in t.rows]
for r in rows:
    print(" | ".join(r))
want = [
    ["Timecode", "Art", "Name / Titel / Ort", "Funktion / Zusatz", "Bemerkung"],
    ["10:00:00", "Titel", "Die Inventur", "Ein Film von Testautor", ""],
    ["10:00:05", "Credit", "Ein Film von", "Testautor", ""],
    ["10:00:09", "Person", "Anna Huber", "Entomologin", ""],
    ["10:00:20", "Ort", "Wien", "Naturhistorisches Museum", ""],
    ["10:00:40", "Person", "John Smith", "Kurator", ""],
    ["10:01:05", "Person", "Erika Beispiel", "", "Schreibweise prüfen"],
]
if rows != want:
    fehler.append(f"Tabelle stimmt nicht:\n{rows}\nerwartet:\n{want}")

# Gleiche Logik wie die FuFF Dialogliste: Zellen mit Tab getrennt, Timecode vorne, Art in Spalte 2
for r in rows[1:]:
    if r[1] == "Person" and not r[2]:
        fehler.append("Person ohne Namen")

if fehler:
    print("\nFEHLER:\n" + "\n".join(fehler))
    sys.exit(1)
print("\nOK")
