import FuFFCore
import Foundation

/// Text- und Dialogliste als Word-Datei – Layout wie die redaktionelle NHM-Liste:
/// A4, Calibri 12, Kopf (Titel, „Text & Dialogliste“, Autor, Sprecher/in, Länge), dann Tabelle
/// links Zeit (MM:SS) + Name/Funktion, rechts Text. OFF-Text fett, O-Ton kursiv,
/// fremdsprachiger O-Ton: Original kursiv, darunter die Übersetzung.
/// Mehrere Sprecher/innen bzw. Overvoices: Name links, Textspalte dezent in der Farbe der Stimme hinterlegt, Legende im Kopf.
enum DocxExport {
    static func x(_ s: String) -> String {
        s.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;").replacingOccurrences(of: "\"", with: "&quot;")
    }

    static func run(_ text: String, bold: Bool = false, italic: Bool = false, shade: String? = nil) -> String {
        var pr = ""
        if bold { pr += "<w:b/>" }
        if italic { pr += "<w:i/>" }
        if let shade { pr += "<w:shd w:val=\"clear\" w:color=\"auto\" w:fill=\"\(shade)\"/>" }
        return "<w:r>\(pr.isEmpty ? "" : "<w:rPr>\(pr)</w:rPr>")<w:t xml:space=\"preserve\">\(x(text))</w:t></w:r>"
    }

    static func para(_ runs: String, after: Int = 120, shade: String? = nil) -> String {
        let shd = shade.map { "<w:shd w:val=\"clear\" w:color=\"auto\" w:fill=\"\($0)\"/>" } ?? ""
        return "<w:p><w:pPr>\(shd)<w:spacing w:after=\"\(after)\"/></w:pPr>\(runs)</w:p>"
    }

    static func lengthLabel(_ seconds: Double) -> String {
        let s = Int(seconds.rounded())
        return "\(s / 60)'\(String(format: "%02d", s % 60))''"
    }

    static func documentXML(blocks: [Block], produktion p: Produktionsdaten, laenge: Double?) -> String {
        var body = ""
        let titel = p.sendetitel.isEmpty ? "Ohne Titel" : p.sendetitel
        body += para(run(titel, bold: true))
        if !p.untertitel.isEmpty { body += para(run(p.untertitel)) }
        body += para(run("Text & Dialogliste"))
        if !p.produktionsnummer.isEmpty { body += para(run("Produktionsnummer: \(p.produktionsnummer)")) }
        if !p.autor.isEmpty { body += para(run("Autor: \(p.autor)")) }
        if !p.regie.isEmpty && p.regie != p.autor { body += para(run("Regie: \(p.regie)")) }
        if !p.sprecher.isEmpty { body += para(run("OFF-Text: \(p.sprecher)")) }
        let farben = StimmFarben.zuordnung(blocks)
        if !farben.isEmpty {
            // Legende: jede Stimme in ihrer Farbe
            var seen: [String] = []
            for b in blocks where !b.stimme.isEmpty && farben[b.stimme] != nil && !seen.contains(b.stimme) { seen.append(b.stimme) }
            var legende = run("Stimmen: ")
            for (i, s) in seen.enumerated() {
                let rolle = blocks.contains { $0.stimme == s && $0.art == .sprecher } ? "OFF" : "Overvoice"
                legende += (i > 0 ? run(" · ") : "") + run(" \(s) ", bold: true, shade: farben[s]) + run(" (\(rolle))")
            }
            body += para(legende)
        }
        if let l = laenge, l > 0 { body += para(run("Länge Doku: \(lengthLabel(l))")) }
        body += para("")

        let border = ["top", "left", "bottom", "right", "insideH", "insideV"]
            .map { "<w:\($0) w:val=\"single\" w:sz=\"4\" w:space=\"0\" w:color=\"auto\"/>" }.joined()
        var tbl = """
        <w:tbl><w:tblPr><w:tblW w:w="9621" w:type="dxa"/><w:tblBorders>\(border)</w:tblBorders>\
        <w:tblLayout w:type="fixed"/><w:tblCellMar><w:top w:w="80" w:type="dxa"/><w:left w:w="120" w:type="dxa"/>\
        <w:bottom w:w="80" w:type="dxa"/><w:right w:w="80" w:type="dxa"/></w:tblCellMar></w:tblPr>\
        <w:tblGrid><w:gridCol w:w="2662"/><w:gridCol w:w="6959"/></w:tblGrid>
        """
        for b in blocks {
            let farbe = b.stimme.isEmpty ? nil : farben[b.stimme]
            var left = run(DialogAnalysis.mmss(b.start))
            if b.art == .oton {
                let lines = b.ohneName ? [] : (b.name.isEmpty ? [b.speaker] : [b.name, b.funktion])   // ohne Person: Stimme aus Transcribe
                for l in lines where !l.isEmpty { left += "<w:r><w:br/></w:r>" + run(l) }
                if b.fremd, !b.stimme.isEmpty { left += "<w:r><w:br/></w:r>" + run("OV: \(b.stimme)") }
            } else if !b.stimme.isEmpty {
                left += "<w:r><w:br/></w:r>" + run(b.stimme, bold: true)
            }
            // Hintergrund der Textspalte in der Farbe der Stimme: OFF-Text ganze Zelle, Overvoice nur die Übersetzung
            var zelle = ""
            var right = ""
            if b.art == .sprecher {
                right = para(run(b.text, bold: true))
                if let farbe { zelle = "<w:shd w:val=\"clear\" w:color=\"auto\" w:fill=\"\(farbe)\"/>" }
            } else if b.fremd {
                right = para(run(b.text, italic: true))
                    + para(run(b.uebersetzung.isEmpty ? "[Übersetzung fehlt]" : b.uebersetzung), shade: farbe)
            } else {
                right = para(run(b.text, italic: true))
            }
            tbl += """
            <w:tr><w:trPr><w:cantSplit/></w:trPr>\
            <w:tc><w:tcPr><w:tcW w:w="2662" w:type="dxa"/></w:tcPr>\(para(left))</w:tc>\
            <w:tc><w:tcPr><w:tcW w:w="6959" w:type="dxa"/>\(zelle)</w:tcPr>\(right)</w:tc></w:tr>
            """
        }
        tbl += "</w:tbl>"
        body += tbl + "<w:p/>"
        return """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main"><w:body>\(body)\
        <w:sectPr><w:pgSz w:w="11906" w:h="16838"/><w:pgMar w:top="1134" w:right="1134" w:bottom="1134" w:left="1134" \
        w:header="708" w:footer="708" w:gutter="0"/></w:sectPr></w:body></w:document>
        """
    }

    static let styles = """
    <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
    <w:styles xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main"><w:docDefaults><w:rPrDefault><w:rPr>\
    <w:rFonts w:ascii="Calibri" w:hAnsi="Calibri" w:eastAsia="Calibri" w:cs="Calibri"/><w:sz w:val="24"/><w:szCs w:val="24"/>\
    <w:lang w:val="de-AT"/></w:rPr></w:rPrDefault><w:pPrDefault><w:pPr><w:spacing w:after="120" w:line="240" w:lineRule="auto"/>\
    </w:pPr></w:pPrDefault></w:docDefaults><w:style w:type="paragraph" w:default="1" w:styleId="Normal"><w:name w:val="Normal"/>\
    </w:style></w:styles>
    """

    static func write(blocks: [Block], produktion: Produktionsdaten, laenge: Double?, to out: URL) throws {
        let fm = FileManager.default
        let dir = fm.temporaryDirectory.appendingPathComponent("dialog-\(UUID().uuidString)")
        defer { try? fm.removeItem(at: dir) }
        try fm.createDirectory(at: dir.appendingPathComponent("_rels"), withIntermediateDirectories: true)
        try fm.createDirectory(at: dir.appendingPathComponent("word/_rels"), withIntermediateDirectories: true)
        let ct = """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types"><Default Extension="rels" \
        ContentType="application/vnd.openxmlformats-package.relationships+xml"/><Default Extension="xml" ContentType="application/xml"/>\
        <Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/>\
        <Override PartName="/word/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.styles+xml"/></Types>
        """
        let rels = """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" \
        Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="word/document.xml"/></Relationships>
        """
        let docRels = """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" \
        Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" Target="styles.xml"/></Relationships>
        """
        try ct.write(to: dir.appendingPathComponent("[Content_Types].xml"), atomically: true, encoding: .utf8)
        try rels.write(to: dir.appendingPathComponent("_rels/.rels"), atomically: true, encoding: .utf8)
        try docRels.write(to: dir.appendingPathComponent("word/_rels/document.xml.rels"), atomically: true, encoding: .utf8)
        try styles.write(to: dir.appendingPathComponent("word/styles.xml"), atomically: true, encoding: .utf8)
        try documentXML(blocks: blocks, produktion: produktion, laenge: laenge)
            .write(to: dir.appendingPathComponent("word/document.xml"), atomically: true, encoding: .utf8)
        let tmp = fm.temporaryDirectory.appendingPathComponent("dialog-\(UUID().uuidString).docx")
        defer { try? fm.removeItem(at: tmp) }
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/zip")
        p.currentDirectoryURL = dir
        p.arguments = ["-X", "-r", "-q", tmp.path, "."]
        try p.run(); p.waitUntilExit()
        guard p.terminationStatus == 0 else { throw TranscriptError.format("Word-Datei konnte nicht gepackt werden") }
        if fm.fileExists(atPath: out.path) { try fm.removeItem(at: out) }
        try fm.copyItem(at: tmp, to: out)
    }
}
