import Foundation

/// A small Word document: a zip of the four XML parts Word needs.
nonisolated enum DocxExporter {
    static func data(for elements: [ExportElement]) -> Data {
        StoredZip.data(files: [
            ("[Content_Types].xml", contentTypes),
            ("_rels/.rels", packageRelations),
            ("word/_rels/document.xml.rels", documentRelations),
            ("word/styles.xml", styles),
            ("word/document.xml", document(elements)),
        ].map { ($0.0, Data($0.1.utf8)) })
    }

    static func document(_ elements: [ExportElement]) -> String {
        let body = elements.map { element in
            switch element {
            case .paragraph(let style, let runs): paragraph(styleName(style), runs)
            case .table(let rows): table(rows)
            case .divider:
                #"<w:p><w:pPr><w:pBdr><w:bottom w:val="single" w:sz="6" w:color="BBBBBB"/></w:pBdr></w:pPr></w:p>"#
            }
        }.joined()
        return header
            + #"<w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main"><w:body>"#
            + body
            + #"<w:sectPr><w:pgSz w:w="11906" w:h="16838"/><w:pgMar w:top="1134" w:right="1134" w:bottom="1134" w:left="1134"/></w:sectPr></w:body></w:document>"#
    }

    private static func styleName(_ style: ExportStyle) -> String {
        switch style {
        case .title: "Title"
        case .heading(let level): "Heading\(min(max(level, 1), 3))"
        case .body: "Normal"
        case .listItem: "ListParagraph"
        case .quote: "Quote"
        case .code: "Code"
        case .detail: "Detail"
        }
    }

    private static func paragraph(_ style: String, _ runs: [ExportRun]) -> String {
        let direction = isRightToLeft(runs.map(\.text).joined()) ? "<w:bidi/>" : ""
        return "<w:p><w:pPr><w:pStyle w:val=\"\(style)\"/>\(direction)</w:pPr>\(runs.map(run).joined())</w:p>"
    }

    private static func run(_ run: ExportRun) -> String {
        var properties = ""
        if run.isCode { properties += #"<w:rFonts w:ascii="Menlo" w:hAnsi="Menlo" w:cs="Menlo"/>"# }
        if run.isBold { properties += "<w:b/>" }
        if run.isItalic { properties += "<w:i/>" }
        let lines = run.text.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline)
            .map { "<w:t xml:space=\"preserve\">\(escaped(String($0)))</w:t>" }
            .joined(separator: "<w:br/>")
        return "<w:r><w:rPr>\(properties)</w:rPr>\(lines)</w:r>"
    }

    private static func table(_ rows: [[String]]) -> String {
        let border = #"w:val="single" w:sz="4" w:color="BBBBBB""#
        let borders = ["top", "left", "bottom", "right", "insideH", "insideV"]
            .map { "<w:\($0) \(border)/>" }
            .joined()
        let body = rows.enumerated().map { index, row in
            let cells = row.map { cell in
                "<w:tc><w:tcPr><w:tcW w:w=\"0\" w:type=\"auto\"/></w:tcPr>"
                    + paragraph("Normal", [ExportRun(text: cell, isBold: index == 0)])
                    + "</w:tc>"
            }.joined()
            return "<w:tr>\(cells)</w:tr>"
        }.joined()
        return "<w:tbl><w:tblPr><w:tblW w:w=\"5000\" w:type=\"pct\"/><w:tblBorders>\(borders)</w:tblBorders></w:tblPr>\(body)</w:tbl><w:p/>"
    }

    /// Arabic and Hebrew paragraphs are laid out from the right.
    private static func isRightToLeft(_ text: String) -> Bool {
        guard let first = text.unicodeScalars.first(where: { $0.properties.isAlphabetic }) else { return false }
        return (0x0590...0x08FF).contains(first.value) || (0xFB1D...0xFEFC).contains(first.value)
    }

    static func escaped(_ text: String) -> String {
        var result = ""
        for scalar in text.unicodeScalars {
            switch scalar {
            case "&": result += "&amp;"
            case "<": result += "&lt;"
            case ">": result += "&gt;"
            case "\t": result += "\t"
            default:
                // XML 1.0 has no way to write the other control characters.
                if scalar.value >= 0x20, scalar.value != 0xFFFE, scalar.value != 0xFFFF {
                    result.unicodeScalars.append(scalar)
                }
            }
        }
        return result
    }

    private static let header = #"<?xml version="1.0" encoding="UTF-8" standalone="yes"?>"#

    private static let contentTypes = header + """
    <Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">\
    <Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>\
    <Default Extension="xml" ContentType="application/xml"/>\
    <Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/>\
    <Override PartName="/word/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.styles+xml"/>\
    </Types>
    """

    private static let packageRelations = header + """
    <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">\
    <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="word/document.xml"/>\
    </Relationships>
    """

    private static let documentRelations = header + """
    <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">\
    <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" Target="styles.xml"/>\
    </Relationships>
    """

    private static var styles: String {
        func style(_ id: String, _ name: String, size: Int, extra: String = "", paragraph: String = "") -> String {
            "<w:style w:type=\"paragraph\" w:styleId=\"\(id)\"><w:name w:val=\"\(name)\"/>"
                + "<w:pPr><w:spacing w:after=\"160\"/>\(paragraph)</w:pPr>"
                + "<w:rPr><w:sz w:val=\"\(size)\"/>\(extra)</w:rPr></w:style>"
        }
        return header
            + #"<w:styles xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main">"#
            + style("Normal", "Normal", size: 22)
            + style("Title", "Title", size: 40, extra: "<w:b/>")
            + style("Heading1", "heading 1", size: 32, extra: "<w:b/>")
            + style("Heading2", "heading 2", size: 28, extra: "<w:b/>")
            + style("Heading3", "heading 3", size: 24, extra: "<w:b/>")
            + style("ListParagraph", "List Paragraph", size: 22, paragraph: #"<w:ind w:left="360" w:hanging="360"/>"#)
            + style("Quote", "Quote", size: 22, extra: #"<w:i/><w:color w:val="555555"/>"#, paragraph: #"<w:ind w:left="360"/>"#)
            + style("Code", "Code", size: 18, extra: #"<w:rFonts w:ascii="Menlo" w:hAnsi="Menlo"/>"#, paragraph: #"<w:shd w:val="clear" w:fill="F4F4F4"/>"#)
            + style("Detail", "Detail", size: 18, extra: #"<w:color w:val="777777"/>"#)
            + "</w:styles>"
    }
}

/// A zip whose files are stored as they are, which is all a small document needs.
nonisolated enum StoredZip {
    static func data(files: [(name: String, data: Data)]) -> Data {
        var archive = Data()
        var directory = Data()
        for file in files {
            let name = Data(file.name.utf8)
            let offset = UInt32(archive.count)
            var common = Data()
            common.append(little: UInt16(20))       // version needed
            common.append(little: UInt16(0x0800))   // names are UTF-8
            common.append(little: UInt16(0))        // stored
            common.append(little: UInt16(0))        // time
            common.append(little: UInt16(0x21))     // 1 January 1980
            common.append(little: crc32(file.data))
            common.append(little: UInt32(file.data.count))
            common.append(little: UInt32(file.data.count))
            common.append(little: UInt16(name.count))
            common.append(little: UInt16(0))        // extra field

            archive.append(little: UInt32(0x0403_4B50))
            archive.append(common)
            archive.append(name)
            archive.append(file.data)

            directory.append(little: UInt32(0x0201_4B50))
            directory.append(little: UInt16(20))    // made by
            directory.append(common)
            directory.append(little: UInt16(0))     // comment
            directory.append(little: UInt16(0))     // disk
            directory.append(little: UInt16(0))     // internal attributes
            directory.append(little: UInt32(0))     // external attributes
            directory.append(little: offset)
            directory.append(name)
        }
        let directoryOffset = UInt32(archive.count)
        archive.append(directory)
        archive.append(little: UInt32(0x0605_4B50))
        archive.append(little: UInt16(0))
        archive.append(little: UInt16(0))
        archive.append(little: UInt16(files.count))
        archive.append(little: UInt16(files.count))
        archive.append(little: UInt32(directory.count))
        archive.append(little: directoryOffset)
        archive.append(little: UInt16(0))
        return archive
    }

    static func crc32(_ data: Data) -> UInt32 {
        var crc: UInt32 = 0xFFFF_FFFF
        for byte in data {
            crc ^= UInt32(byte)
            for _ in 0..<8 {
                crc = crc & 1 == 1 ? (crc >> 1) ^ 0xEDB8_8320 : crc >> 1
            }
        }
        return ~crc
    }
}

private extension Data {
    nonisolated mutating func append<T: FixedWidthInteger>(little value: T) {
        Swift.withUnsafeBytes(of: value.littleEndian) { append(contentsOf: $0) }
    }
}
