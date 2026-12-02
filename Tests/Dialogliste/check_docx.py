"""Prüft die erzeugte Text- und Dialogliste (synthetische Testdaten)."""
import sys
import docx

path, mode = sys.argv[1], (sys.argv[2] if len(sys.argv) > 2 else "voll")
d = docx.Document(path)
fails = []
paras = [p.text for p in d.paragraphs if p.text.strip()]
for want in ["Die Inventur", "Text & Dialogliste", "Autor: Testautor", "Länge Doku: 1'00''"] + ([] if mode == "tc" else ["OFF-Text: Maria Muster"]):
    if want not in paras:
        fails.append(f"Kopfzeile fehlt: {want!r} (da: {paras[:8]})")
if d.paragraphs and not any(r.bold for r in d.paragraphs[0].runs):
    fails.append("Titel nicht fett")
rows = d.tables[0].rows
def left(i): return rows[i].cells[0].text
def right(i): return rows[i].cells[1].paragraphs
def runs(i, p=0): return [r for r in right(i)[p].runs if r.text.strip()]
if len(rows) != 6:
    fails.append(f"{len(rows)} Blöcke statt 6: " + " / ".join(left(i).replace("\n", " ") for i in range(len(rows))))
else:
    # 1: Off-Stimme fett, ohne Namen
    if left(0) != "00:00": fails.append(f"Block 1 links: {left(0)!r}")
    if not all(r.bold for r in runs(0)) or any(r.italic for r in runs(0)): fails.append("Off-Stimme nicht fett")
    # 2+3: O-Ton Huber – jeder Transcribe-Absatz eine eigene Zeile, kursiv
    if left(1) != "00:09\nAnna Huber\nEntomologin": fails.append(f"Block 2 links: {left(1)!r}")
    if "Nummer" not in rows[1].cells[1].text: fails.append("Block 2: Text fehlt")
    if left(2) != "00:21\nAnna Huber\nEntomologin" or "lohnt sich" not in rows[2].cells[1].text:
        fails.append(f"Block 3: {left(2)!r} – Absätze sollen getrennt bleiben")
    if not all(r.italic for r in runs(1)) or any(r.bold for r in runs(1)): fails.append("O-Ton nicht kursiv")
    if left(3) != "00:28": fails.append(f"Block 4 links: {left(3)!r}")
    # 5: fremdsprachig: Original kursiv, Übersetzung normal darunter
    if left(4) != "00:36\nJohn Smith\nKurator": fails.append(f"Block 5 links: {left(4)!r}")
    ps = [p for p in right(4) if p.text.strip()]
    if len(ps) != 2: fails.append(f"Block 5: {len(ps)} Absätze statt Original + Übersetzung")
    else:
        if not ps[0].text.startswith("We have") or not all(r.italic for r in ps[0].runs if r.text.strip()):
            fails.append("Block 5: Original nicht kursiv / falsch")
        if not ps[1].text.startswith("Wir arbeiten") or any(r.italic for r in ps[1].runs if r.text.strip()):
            fails.append(f"Block 5: Übersetzung falsch: {ps[1].text!r}")
    # 6: unbekannte Person – Stimme aus Transcribe, kein erfundener Name
    if left(5) != "00:51\nSprecher 4": fails.append(f"Block 6 links: {left(5)!r}")
    if '"bitte"' not in rows[5].cells[1].text: fails.append(f"Block 6: Anführungszeichen verloren: {rows[5].cells[1].text!r}")
print(f"{path}: {'OK' if not fails else 'FEHLER'}")
for f in fails: print("  -", f)
sys.exit(1 if fails else 0)
