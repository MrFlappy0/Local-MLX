import CoreText
import Foundation

/// A4 pages laid out with Core Text, the same on Mac, iPhone and iPad.
nonisolated enum PDFExporter {
    private static let page = CGRect(x: 0, y: 0, width: 595, height: 842)
    private static let margin: CGFloat = 56

    static func data(for elements: [ExportElement]) -> Data {
        let text = attributedString(elements)
        let output = NSMutableData()
        var mediaBox = page
        guard let consumer = CGDataConsumer(data: output),
              let context = CGContext(consumer: consumer, mediaBox: &mediaBox, nil)
        else { return Data() }

        let framesetter = CTFramesetterCreateWithAttributedString(text)
        let area = CGPath(rect: page.insetBy(dx: margin, dy: margin), transform: nil)
        var location = 0
        repeat {
            context.beginPDFPage(nil)
            let frame = CTFramesetterCreateFrame(framesetter, CFRange(location: location, length: 0), area, nil)
            CTFrameDraw(frame, context)
            let drawn = CTFrameGetVisibleStringRange(frame).length
            context.endPDFPage()
            guard drawn > 0 else { break }
            location += drawn
        } while location < text.length
        context.closePDF()
        return output as Data
    }

    private static func attributedString(_ elements: [ExportElement]) -> NSAttributedString {
        let result = NSMutableAttributedString()
        for element in elements {
            switch element {
            case .paragraph(let style, let runs):
                append(runs, style: style, to: result)
            case .table(let rows):
                for (index, row) in rows.enumerated() {
                    append(
                        [ExportRun(text: row.joined(separator: "  |  "), isBold: index == 0)],
                        style: .listItem,
                        to: result
                    )
                }
            case .divider:
                append([ExportRun(text: "———")], style: .detail, to: result)
            }
        }
        return result
    }

    private static func append(_ runs: [ExportRun], style: ExportStyle, to result: NSMutableAttributedString) {
        let size: CGFloat = switch style {
        case .title: 20
        case .heading(let level): level <= 1 ? 16 : level == 2 ? 14 : 12
        case .code, .detail: 9
        case .body, .listItem, .quote: 11
        }
        let isHeading = switch style {
        case .title, .heading: true
        default: false
        }
        let indent: CGFloat = style == .quote || style == .code ? 16 : 0
        let paragraph = paragraphStyle(
            indent: indent,
            hangingIndent: style == .listItem ? 14 : 0,
            spaceBefore: isHeading ? 8 : 0,
            spaceAfter: style == .listItem ? 3 : 8
        )
        for (index, run) in runs.enumerated() {
            let name = fontName(
                isCode: run.isCode || style == .code,
                isBold: run.isBold || isHeading,
                isItalic: run.isItalic || style == .quote
            )
            let text = index == runs.count - 1 ? run.text + "\n" : run.text
            var attributes: [NSAttributedString.Key: Any] = [
                NSAttributedString.Key(kCTFontAttributeName as String): CTFontCreateWithName(name as CFString, size, nil),
                NSAttributedString.Key(kCTParagraphStyleAttributeName as String): paragraph,
            ]
            if style == .detail {
                attributes[NSAttributedString.Key(kCTForegroundColorAttributeName as String)] = CGColor(gray: 0.45, alpha: 1)
            }
            result.append(NSAttributedString(string: text, attributes: attributes))
        }
    }

    private static func fontName(isCode: Bool, isBold: Bool, isItalic: Bool) -> String {
        if isCode { return isBold ? "Menlo-Bold" : "Menlo-Regular" }
        return switch (isBold, isItalic) {
        case (true, true): "Helvetica-BoldOblique"
        case (true, false): "Helvetica-Bold"
        case (false, true): "Helvetica-Oblique"
        case (false, false): "Helvetica"
        }
    }

    private static func paragraphStyle(
        indent: CGFloat,
        hangingIndent: CGFloat,
        spaceBefore: CGFloat,
        spaceAfter: CGFloat
    ) -> CTParagraphStyle {
        let values: [CGFloat] = [indent, indent + hangingIndent, spaceBefore, spaceAfter]
        let specifiers: [CTParagraphStyleSpecifier] = [
            .firstLineHeadIndent, .headIndent, .paragraphSpacingBefore, .paragraphSpacing,
        ]
        return values.withUnsafeBufferPointer { buffer in
            let settings = specifiers.enumerated().map { index, specifier in
                CTParagraphStyleSetting(
                    spec: specifier,
                    valueSize: MemoryLayout<CGFloat>.size,
                    value: buffer.baseAddress! + index
                )
            }
            return CTParagraphStyleCreate(settings, settings.count)
        }
    }
}
