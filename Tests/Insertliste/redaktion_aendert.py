"""Simuliert die Redaktion: ändert die exportierte Insertliste. Aufruf: redaktion_aendert.py ein.docx aus.docx"""
import sys
import docx

d = docx.Document(sys.argv[1])
t = d.tables[0]
for r in t.rows:
    c = r.cells
    if c[2].text == "Anna Huber":
        c[2].paragraphs[0].runs[0].text = "Anna Hubert"           # Schreibweise korrigiert
    if c[2].text == "John Smith":
        c[3].paragraphs[0].runs[0].text = "Kurator, Naturhistorisches Museum"
row = t.add_row().cells                                           # neue Zeile der Redaktion
row[0].text, row[1].text, row[2].text, row[3].text = "10:01:20", "Ort", "Graz", ""
ab = d.tables[1]
ab.rows[1].cells[1].paragraphs[0].runs[0].text = "Sam Muster, Lu Neu"
d.save(sys.argv[2])
