import Foundation

/// Schreibt die Schnittliste als Excel-Datei im Layout der ORF-Ausschnitt-Erfassung.
enum XLSXExport {
    // Stil-Nummern (Reihenfolge wie in cellXfs unten)
    enum S: Int {
        case plain = 0, title, label, labelBig, value, date, time, note, noteCenter, head, timeHead, cell, cellTime, box, cellLeft
    }

    enum Value {
        case text(String)
        case number(Double)
        case empty
    }

    struct Cell { var ref: String; var value: Value; var style: S }

    static let cols = ["A", "B", "C", "D", "E", "F", "G", "H", "I", "J"]

    static func data(project p: Project, transcripts: TranscriptLibrary?) throws -> Data {
        var cells: [Int: [String: Cell]] = [:]
        var merges: [String] = []

        func put(_ ref: String, _ v: Value, _ st: S) {
            let row = Int(ref.drop(while: { $0.isLetter }))!
            cells[row, default: [:]][ref] = Cell(ref: ref, value: v, style: st)
        }
        /// Zellbereich (z. B. "A1:H1") zusammenfassen; alle Zellen bekommen den Stil (wegen Rahmen/Füllung).
        func area(_ range: String, _ v: Value, _ st: S) {
            let parts = range.split(separator: ":").map(String.init)
            let row = Int(parts[0].drop(while: { $0.isLetter }))!
            let c0 = cols.firstIndex(of: String(parts[0].prefix(while: { $0.isLetter })))!
            let c1 = parts.count > 1 ? cols.firstIndex(of: String(parts[1].prefix(while: { $0.isLetter })))! : c0
            for c in c0...c1 { put("\(cols[c])\(row)", c == c0 ? v : .empty, st) }
            if c1 > c0 { merges.append(range) }
        }
        func t(_ s: String) -> Value { s.isEmpty ? .empty : .text(s) }
        let h = p.header

        // Kopf (Layout der ORF-Vorlage)
        area("A1:H1", t("AUSSCHNITT-ERFASSUNG"), .title)
        area("I1", t("DATUM:"), .label)
        area("J1", .number(serial(h.datum)), .date)

        area("A2:B2", t("Titel:"), .labelBig)
        area("C2:H2", t(h.titel), .value)
        area("I2", t("SENDEDATUM:"), .label)
        area("J2", h.sendedatum.map { Value.number(serial($0)) } ?? Value.empty, .date)

        area("A3:C3", t("Prod.Nummer:"), .label)
        area("D3:E3", t(h.prodNummer), .value)
        area("F3", t("Material-Nummer:"), .label)
        area("G3:H3", t(h.materialNummer), .value)
        area("I3", t("GESAMTLÄNGE:"), .label)
        area("J3", .number(Double(p.totalLength) / 86400), .time)

        area("A4:C4", t("Produktionsart:"), .label)
        area("D4:E4", t(h.produktionsart), .value)
        area("F4:H4", t("Eigenproduktionen/Auftragsproduktion/Koproduktion"), .note)
        area("I4:J4", t("alle Zeitangaben:  hh:mm:ss"), .noteCenter)

        area("A5:C5", t("Produzent:"), .label)
        area("D5:F5", t(h.produzent), .value)
        area("G5:H5", t("Autor / Gestalter:"), .label)
        area("I5:J5", t(h.autor), .value)

        area("A6:C6", t("S-Verantwortl./ Redakteur:"), .label)
        area("D6:F6", t(h.redakteur), .value)
        area("G6:H6", t("Regisseurin:"), .label)
        area("I6:J6", t(h.regie), .value)

        area("A7:C7", t("Für die Richtigkeit des Inhalts:"), .label)
        area("D7:F7", t(h.fuerRichtigkeit), .value)
        area("G7:H7", t("Abteilung:"), .label)
        area("I7", t(h.abteilung), .value)
        area("J7", .empty, .value)

        area("A8:J8", .empty, .box)

        area("A9", t("Nr."), .head)
        area("B9", t("TC IN"), .head)
        area("C9", t("TC OUT"), .head)
        area("D9", t("LÄNGE"), .head)
        area("E9", t("MOTIV / BESCHREIBUNG"), .head)
        area("F9:G9", t("QUELLE"), .head)
        area("H9", t("HERKUNFT"), .head)
        area("I9", t("URHEBER / LIZENZGEBER"), .head)
        area("J9", t("RECHTEUMFANG"), .head)

        area("A10", .empty, .box)
        area("B10:C10", t("Gesamt-Sendelänge:"), .timeHead)
        let sum = p.rows.reduce(0) { $0 + p.length($1) }
        area("D10", .number(Double(sum) / 86400), .timeHead)
        area("E10:J10", .empty, .box)

        // Zeilen
        for (i, row) in p.rows.enumerated() {
            let r = 11 + i
            area("A\(r)", .number(Double(i + 1)), .cell)
            area("B\(r)", .number(Double(p.tcIn(row)) / 86400), .cellTime)
            area("C\(r)", .number(Double(p.tcOut(row)) / 86400), .cellTime)
            area("D\(r)", .number(Double(p.length(row)) / 86400), .cellTime)
            area("E\(r)", t(p.motiv(row, transcripts: transcripts)), .cellLeft)
            area("F\(r):G\(r)", t(p.category(of: row).name), .cell)
            // Herkunft und Urheber/Lizenzgeber sind eine gemeinsame Spalte
            area("H\(r):I\(r)", t(p.herkunft(row)), .cell)
            area("J\(r)", t(p.rechte(row)), .cell)
        }

        let heights: [Int: Double] = [1: 40, 2: 33, 3: 30, 4: 30, 5: 30, 6: 30, 7: 30, 8: 8, 9: 27, 10: 15]
        var sheetRows = ""
        for r in cells.keys.sorted() {
            let ht = heights[r] ?? 20
            sheetRows += "<row r=\"\(r)\" ht=\"\(ht)\" customHeight=\"1\">"
            for c in cells[r]!.values.sorted(by: { colIndex($0.ref) < colIndex($1.ref) }) {
                switch c.value {
                case .empty: sheetRows += "<c r=\"\(c.ref)\" s=\"\(c.style.rawValue)\"/>"
                case .number(let n): sheetRows += "<c r=\"\(c.ref)\" s=\"\(c.style.rawValue)\"><v>\(n)</v></c>"
                case .text(let tx):
                    sheetRows += "<c r=\"\(c.ref)\" s=\"\(c.style.rawValue)\" t=\"inlineStr\"><is><t xml:space=\"preserve\">\(x(tx))</t></is></c>"
                }
            }
            sheetRows += "</row>"
        }

        let widths: [(Int, Double)] = [(1, 5.5), (2, 14), (3, 14), (4, 23), (5, 44), (6, 21), (7, 8.5), (8, 21), (9, 21), (10, 48)]

        let sheet = """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships"><sheetPr><pageSetUpPr fitToPage="1"/></sheetPr><sheetViews><sheetView workbookViewId="0" zoomScale="110"><pane ySplit="10" topLeftCell="A11" activePane="bottomLeft" state="frozen"/></sheetView></sheetViews><sheetFormatPr defaultRowHeight="15"/><cols>\(widths.map { "<col min=\"\($0.0)\" max=\"\($0.0)\" width=\"\($0.1)\" customWidth=\"1\"/>" }.joined())</cols><sheetData>\(sheetRows)</sheetData><mergeCells count="\(merges.count)">\(merges.map { "<mergeCell ref=\"\($0)\"/>" }.joined())</mergeCells><printOptions horizontalCentered="1"/><pageMargins left="0.4" right="0.4" top="0.5" bottom="0.5" header="0.3" footer="0.3"/><pageSetup paperSize="9" orientation="landscape" fitToWidth="1" fitToHeight="0"/></worksheet>
        """

        let workbook = """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships"><sheets><sheet name="Ausschnitterfassung" sheetId="1" r:id="rId1"/></sheets><definedNames><definedName name="_xlnm.Print_Titles" localSheetId="0">Ausschnitterfassung!$9:$9</definedName></definedNames></workbook>
        """
        let workbookRels = """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet1.xml"/><Relationship Id="rId2" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" Target="styles.xml"/></Relationships>
        """
        let rels = """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/></Relationships>
        """
        let contentTypes = """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types"><Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/><Default Extension="xml" ContentType="application/xml"/><Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/><Override PartName="/xl/worksheets/sheet1.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/><Override PartName="/xl/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml"/></Types>
        """

        return try archive([
            ("[Content_Types].xml", contentTypes),
            ("_rels/.rels", rels),
            ("xl/workbook.xml", workbook),
            ("xl/_rels/workbook.xml.rels", workbookRels),
            ("xl/styles.xml", styles),
            ("xl/worksheets/sheet1.xml", sheet),
        ])
    }

    // MARK: - Formate

    /// Schriften: 0 Arial 10, 1 Arial 14 fett, 2 Arial 9 fett, 3 Arial 11 fett, 4 Arial 9, 5 Arial 9 kursiv, 6 Arial 10
    /// Füllungen: 2 = grau. Rahmen: 1 = dünn rundum.
    private static let styles = """
    <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
    <styleSheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main"><numFmts count="2"><numFmt numFmtId="164" formatCode="hh&quot;:&quot;mm&quot;:&quot;ss"/><numFmt numFmtId="165" formatCode="dd.mm.yyyy"/></numFmts><fonts count="7"><font><sz val="10"/><name val="Arial"/></font><font><b/><sz val="14"/><name val="Arial"/></font><font><b/><sz val="9"/><name val="Arial"/></font><font><b/><sz val="11"/><name val="Arial"/></font><font><sz val="9"/><name val="Arial"/></font><font><i/><sz val="9"/><name val="Arial"/></font><font><sz val="10"/><name val="Arial"/></font></fonts><fills count="3"><fill><patternFill patternType="none"/></fill><fill><patternFill patternType="gray125"/></fill><fill><patternFill patternType="solid"><fgColor rgb="FFBFBFBF"/><bgColor indexed="64"/></patternFill></fill></fills><borders count="2"><border><left/><right/><top/><bottom/><diagonal/></border><border><left style="thin"/><right style="thin"/><top style="thin"/><bottom style="thin"/><diagonal/></border></borders><cellStyleXfs count="1"><xf numFmtId="0" fontId="0" fillId="0" borderId="0"/></cellStyleXfs><cellXfs count="15">\
    <xf numFmtId="0" fontId="0" fillId="0" borderId="0" xfId="0"/>\
    <xf numFmtId="0" fontId="1" fillId="2" borderId="1" xfId="0" applyFont="1" applyFill="1" applyBorder="1" applyAlignment="1"><alignment horizontal="left" vertical="center"/></xf>\
    <xf numFmtId="0" fontId="2" fillId="2" borderId="1" xfId="0" applyFont="1" applyFill="1" applyBorder="1" applyAlignment="1"><alignment horizontal="left" vertical="center" wrapText="1"/></xf>\
    <xf numFmtId="0" fontId="3" fillId="2" borderId="1" xfId="0" applyFont="1" applyFill="1" applyBorder="1" applyAlignment="1"><alignment horizontal="left" vertical="center"/></xf>\
    <xf numFmtId="0" fontId="6" fillId="0" borderId="1" xfId="0" applyFont="1" applyBorder="1" applyAlignment="1"><alignment horizontal="left" vertical="center" wrapText="1"/></xf>\
    <xf numFmtId="165" fontId="6" fillId="0" borderId="1" xfId="0" applyNumberFormat="1" applyFont="1" applyBorder="1" applyAlignment="1"><alignment horizontal="center" vertical="center"/></xf>\
    <xf numFmtId="164" fontId="6" fillId="0" borderId="1" xfId="0" applyNumberFormat="1" applyFont="1" applyBorder="1" applyAlignment="1"><alignment horizontal="center" vertical="center"/></xf>\
    <xf numFmtId="0" fontId="5" fillId="2" borderId="1" xfId="0" applyFont="1" applyFill="1" applyBorder="1" applyAlignment="1"><alignment horizontal="left" vertical="center" wrapText="1"/></xf>\
    <xf numFmtId="0" fontId="5" fillId="2" borderId="1" xfId="0" applyFont="1" applyFill="1" applyBorder="1" applyAlignment="1"><alignment horizontal="center" vertical="center" wrapText="1"/></xf>\
    <xf numFmtId="0" fontId="2" fillId="2" borderId="1" xfId="0" applyFont="1" applyFill="1" applyBorder="1" applyAlignment="1"><alignment horizontal="center" vertical="center" wrapText="1"/></xf>\
    <xf numFmtId="164" fontId="2" fillId="2" borderId="1" xfId="0" applyNumberFormat="1" applyFont="1" applyFill="1" applyBorder="1" applyAlignment="1"><alignment horizontal="center" vertical="center"/></xf>\
    <xf numFmtId="0" fontId="4" fillId="0" borderId="1" xfId="0" applyFont="1" applyBorder="1" applyAlignment="1"><alignment horizontal="center" vertical="center" wrapText="1"/></xf>\
    <xf numFmtId="164" fontId="4" fillId="0" borderId="1" xfId="0" applyNumberFormat="1" applyFont="1" applyBorder="1" applyAlignment="1"><alignment horizontal="center" vertical="center"/></xf>\
    <xf numFmtId="0" fontId="0" fillId="0" borderId="1" xfId="0" applyBorder="1"/>\
    <xf numFmtId="0" fontId="4" fillId="0" borderId="1" xfId="0" applyFont="1" applyBorder="1" applyAlignment="1"><alignment horizontal="left" vertical="center" wrapText="1"/></xf>\
    </cellXfs><cellStyles count="1"><cellStyle name="Standard" xfId="0" builtinId="0"/></cellStyles></styleSheet>
    """

    // MARK: - Hilfen

    private static func x(_ s: String) -> String {
        s.replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
    }

    private static func colIndex(_ ref: String) -> Int {
        ref.prefix(while: { $0.isLetter }).unicodeScalars.reduce(0) { $0 * 26 + Int($1.value) - 64 }
    }

    /// Excel-Datumswert (Tage seit 30.12.1899), nur das Kalenderdatum.
    private static func serial(_ date: Date) -> Double {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "UTC")!
        let local = Calendar.current.dateComponents([.year, .month, .day], from: date)
        let base = cal.date(from: DateComponents(year: 1899, month: 12, day: 30))!
        let day = cal.date(from: local)!
        return (day.timeIntervalSince(base) / 86400).rounded()
    }

    private static func archive(_ files: [(String, String)]) throws -> Data {
        let fm = FileManager.default
        let dir = fm.temporaryDirectory.appendingPathComponent("xlsx-\(UUID().uuidString)")
        defer { try? fm.removeItem(at: dir) }
        for (path, content) in files {
            let url = dir.appendingPathComponent(path)
            try fm.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try content.write(to: url, atomically: true, encoding: .utf8)
        }
        let out = dir.appendingPathComponent("out.xlsx")
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/zip")
        p.currentDirectoryURL = dir
        p.arguments = ["-X", "-q", "-r", out.path, "[Content_Types].xml", "_rels", "xl"]
        try p.run()
        p.waitUntilExit()
        return try Data(contentsOf: out)
    }
}
