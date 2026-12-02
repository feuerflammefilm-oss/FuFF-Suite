import FuFFCore
import Foundation

/// Insertliste als Word-Datei für den Sender (zur Kontrolle der Schreibweisen):
/// A4, Calibri 11, Kopf (Titel, „Insertliste“, Produktionsdaten, Länge), dann Tabelle
/// Timecode | Art | Name / Titel / Ort | Funktion / Zusatz (| Bemerkung).
/// Die FuFF Dialogliste liest diese Tabelle wieder ein (Timecode in der ersten Spalte, Art in der zweiten).
enum DocxExport {
    static func x(_ s: String) -> String {
        s.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;").replacingOccurrences(of: "\"", with: "&quot;")
    }

    static func run(_ text: String, bold: Bool = false, italic: Bool = false, size: Int? = nil, grau: Bool = false) -> String {
        var pr = ""
        if bold { pr += "<w:b/>" }
        if italic { pr += "<w:i/>" }
        if grau { pr += "<w:color w:val=\"666666\"/>" }
        if let size { pr += "<w:sz w:val=\"\(size)\"/><w:szCs w:val=\"\(size)\"/>" }
        return "<w:r>\(pr.isEmpty ? "" : "<w:rPr>\(pr)</w:rPr>")<w:t xml:space=\"preserve\">\(x(text))</w:t></w:r>"
    }

    static func para(_ runs: String, after: Int = 60) -> String {
        "<w:p><w:pPr><w:spacing w:after=\"\(after)\"/></w:pPr>\(runs)</w:p>"
    }

    static func lengthLabel(_ seconds: Double) -> String {
        let s = Int(seconds.rounded())
        return "\(s / 60)'\(String(format: "%02d", s % 60))''"
    }

    static func documentXML(_ projekt: InsertProjekt) -> String {
        let p = projekt.produktion
        var body = ""
        body += para(run("Insertliste", bold: true, size: 32), after: 120)
        let titel = p.sendetitel.isEmpty ? "Ohne Titel" : p.sendetitel
        body += para(run(titel, bold: true, size: 26))
        if !p.untertitel.isEmpty { body += para(run(p.untertitel)) }
        var kopf: [(String, String)] = [
            ("Produktionsnummer", p.produktionsnummer), ("Folgenummer", p.folgenummer),
            ("Regie", p.regie), ("Autor / Gestaltung", p.autor == p.regie ? "" : p.autor),
            ("Redaktion", p.redaktion.isEmpty ? p.sendungsverantwortlich : p.redaktion),
            ("Produktion", p.firma), ("1. Sendedatum", p.sendedatum1),
        ]
        if let l = projekt.laengeSekunden, l > 0 { kopf.append(("Länge", lengthLabel(l))) }
        kopf.append(("Film-Start-TC", projekt.tcString(projekt.startFrames)))
        for (k, v) in kopf where !v.isEmpty { body += para(run("\(k): ", grau: true) + run(v)) }
        body += para("", after: 120)

        let liste = projekt.sortiert.filter { !$0.isEmpty }
        let mitBemerkung = liste.contains { !$0.bemerkung.trimmingCharacters(in: .whitespaces).isEmpty }
        let cols = mitBemerkung ? [1700, 900, 2700, 2700, 1640] : [1700, 1000, 3460, 3480]
        let border = ["top", "left", "bottom", "right", "insideH", "insideV"]
            .map { "<w:\($0) w:val=\"single\" w:sz=\"4\" w:space=\"0\" w:color=\"999999\"/>" }.joined()
        var tbl = """
        <w:tbl><w:tblPr><w:tblW w:w="\(cols.reduce(0, +))" w:type="dxa"/><w:tblBorders>\(border)</w:tblBorders>\
        <w:tblLayout w:type="fixed"/><w:tblCellMar><w:top w:w="60" w:type="dxa"/><w:left w:w="100" w:type="dxa"/>\
        <w:bottom w:w="60" w:type="dxa"/><w:right w:w="80" w:type="dxa"/></w:tblCellMar></w:tblPr>\
        <w:tblGrid>\(cols.map { "<w:gridCol w:w=\"\($0)\"/>" }.joined())</w:tblGrid>
        """
        func cell(_ w: Int, _ content: String, shade: Bool = false) -> String {
            "<w:tc><w:tcPr><w:tcW w:w=\"\(w)\" w:type=\"dxa\"/>\(shade ? "<w:shd w:val=\"clear\" w:color=\"auto\" w:fill=\"E7E6E6\"/>" : "")</w:tcPr>\(para(content, after: 0))</w:tc>"
        }
        var head = ["Timecode", "Art", "Name / Titel / Ort", "Funktion / Zusatz"]
        if mitBemerkung { head.append("Bemerkung") }
        tbl += "<w:tr><w:trPr><w:tblHeader/><w:cantSplit/></w:trPr>"
            + zip(cols, head).map { cell($0, run($1, bold: true), shade: true) }.joined() + "</w:tr>"
        for e in liste {
            var cells = [
                cell(cols[0], run(projekt.tcString(e.tc))),
                cell(cols[1], run(e.art.label)),
                cell(cols[2], run(e.zeile1, bold: e.art == .person)),
                cell(cols[3], run(e.zeile2)),
            ]
            if mitBemerkung { cells.append(cell(cols[4], run(e.bemerkung, italic: true))) }
            tbl += "<w:tr><w:trPr><w:cantSplit/></w:trPr>" + cells.joined() + "</w:tr>"
        }
        tbl += "</w:tbl>"
        body += tbl

        // Abspann: Überschrift mit Timecode, dann Tabelle Funktion | Namen
        let ab = Abspann.zeilen(projekt.abspann)
        if !ab.isEmpty {
            body += para("", after: 120)
            let tc = projekt.abspannTC.map { " ab \(projekt.tcString($0))" } ?? ""
            body += para(run("(Abspann\(tc))", bold: true, size: 26), after: 120)
            let ac = [3000, 6000]
            var at = """
            <w:tbl><w:tblPr><w:tblW w:w="\(ac.reduce(0, +))" w:type="dxa"/><w:tblBorders>\(border)</w:tblBorders>\
            <w:tblLayout w:type="fixed"/><w:tblCellMar><w:top w:w="60" w:type="dxa"/><w:left w:w="100" w:type="dxa"/>\
            <w:bottom w:w="60" w:type="dxa"/><w:right w:w="80" w:type="dxa"/></w:tblCellMar></w:tblPr>\
            <w:tblGrid>\(ac.map { "<w:gridCol w:w=\"\($0)\"/>" }.joined())</w:tblGrid>
            """
            for z in ab {
                at += "<w:tr><w:trPr><w:cantSplit/></w:trPr>" + cell(ac[0], run(z.rolle, grau: true)) + cell(ac[1], run(z.namen)) + "</w:tr>"
            }
            at += "</w:tbl>"
            body += at
        }
        body += "<w:p/>"
        return """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main"><w:body>\(body)\
        <w:sectPr><w:pgSz w:w="11906" w:h="16838"/><w:pgMar w:top="1134" w:right="1000" w:bottom="1134" w:left="1134" \
        w:header="708" w:footer="708" w:gutter="0"/></w:sectPr></w:body></w:document>
        """
    }

    static let styles = """
    <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
    <w:styles xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main"><w:docDefaults><w:rPrDefault><w:rPr>\
    <w:rFonts w:ascii="Calibri" w:hAnsi="Calibri" w:eastAsia="Calibri" w:cs="Calibri"/><w:sz w:val="22"/><w:szCs w:val="22"/>\
    <w:lang w:val="de-AT"/></w:rPr></w:rPrDefault><w:pPrDefault><w:pPr><w:spacing w:after="60" w:line="240" w:lineRule="auto"/>\
    </w:pPr></w:pPrDefault></w:docDefaults><w:style w:type="paragraph" w:default="1" w:styleId="Normal"><w:name w:val="Normal"/>\
    </w:style></w:styles>
    """

    static func write(_ projekt: InsertProjekt, to out: URL) throws {
        let fm = FileManager.default
        let dir = fm.temporaryDirectory.appendingPathComponent("insert-\(UUID().uuidString)")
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
        try documentXML(projekt).write(to: dir.appendingPathComponent("word/document.xml"), atomically: true, encoding: .utf8)
        let tmp = fm.temporaryDirectory.appendingPathComponent("insert-\(UUID().uuidString).docx")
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
