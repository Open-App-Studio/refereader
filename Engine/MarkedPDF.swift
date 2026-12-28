import CoreText
import PDFKit
import UIKit

/// A copy of the paper with the marks and comments in it, for someone who does not have this app.
///
/// Marks become ordinary PDF annotations, so any reader shows them. The original file is not touched.
struct MarkedPDF: Sendable {
    struct Options: Hashable, Sendable {
        /// Adds the comments as text after the last page.
        var listsComments = true
        /// Off by default: these notes were written for the committee, not for the authors.
        var includesCommittee = false
    }

    enum Problem: Error { case unreadable, unwritable }

    /// A mark with the name it goes by in the export.
    private struct Entry {
        var mark: Mark
        /// "W1" or "Q2". Nil for a mark without a comment, which is only highlighted.
        var label: String?
        /// The comment as it reads in the review.
        var text: String
    }

    var paper: Paper
    var reading: PaperReading?
    var options = Options()

    /// Writes the copy into a folder and returns it.
    func write(from source: URL, to folder: URL) async throws -> URL {
        try await Task.detached(priority: .userInitiated) {
            guard let document = PDFDocument(url: source) else { throw Problem.unreadable }
            let entries = entries
            for entry in entries {
                guard let page = document.page(at: entry.mark.place.page) else { continue }
                annotations(for: entry, on: page.bounds(for: .cropBox)).forEach(page.addAnnotation)
            }
            if options.listsComments, let list = list(of: entries, size: document.page(at: 0)?.bounds(for: .cropBox).size) {
                for index in 0..<list.pageCount {
                    if let page = list.page(at: index) { document.insert(page, at: document.pageCount) }
                }
            }
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let file = folder.appending(path: fileName)
            guard let data = document.dataRepresentation() else { throw Problem.unwritable }
            try data.write(to: file, options: [.atomic, .completeFileProtectionUnlessOpen])
            return file
        }.value
    }

    /// Safe in every file system: letters, digits, spaces and hyphens only.
    var fileName: String {
        let kept = paper.title.map { $0.isLetter || $0.isNumber || $0 == "-" ? $0 : " " }
        let words = String(kept).split(separator: " ")
        var name = ""
        for word in words where name.count + word.count < 60 { name += (name.isEmpty ? "" : " ") + word }
        return (name.isEmpty ? "Paper" : name) + " - reviewed.pdf"
    }

    // MARK: Marks

    /// Numbers match the review text, so W2 here is W2 there.
    private var entries: [Entry] {
        Mark.Kind.allCases.flatMap { kind -> [Entry] in
            var number = 0
            return paper.marks(kind).filter { !$0.isForCommittee }.map { mark in
                guard mark.isFinished else { return Entry(mark: mark, label: nil, text: "") }
                number += 1
                return Entry(mark: mark, label: Self.prefix(kind) + "\(number)", text: ReviewWriter.line(for: mark, in: paper))
            }
        } + committeeEntries
    }

    private var committeeEntries: [Entry] {
        guard options.includesCommittee else { return [] }
        return paper.marks.filter { $0.isForCommittee && $0.isFinished }.enumerated().map { index, mark in
            Entry(mark: mark, label: "C\(index + 1)", text: ReviewWriter.line(for: mark, in: paper))
        }
    }

    private static func prefix(_ kind: Mark.Kind) -> String {
        switch kind {
        case .major: "W"
        case .minor: "M"
        case .typo: "T"
        case .question: "Q"
        case .strength: "S"
        }
    }

    private func annotations(for entry: Entry, on page: CGRect) -> [PDFAnnotation] {
        let mark = entry.mark
        let ink = mark.kind.ink
        let bounds = mark.bounds.intersection(page.insetBy(dx: 3, dy: 3))
        guard !bounds.isNull else { return [] }

        let shape: PDFAnnotation
        if mark.shape == .area {
            shape = DrawnAnnotation(.frame, ink: ink, bounds: bounds)
        } else {
            shape = PDFAnnotation(bounds: bounds, forType: .highlight, withProperties: nil)
            // A highlight has no transparency of its own in a PDF, so the color itself has to be pale.
            shape.color = ink.paler
            // Corners count from the lower left of the annotation, top edge first.
            shape.quadrilateralPoints = mark.boxes.flatMap { box -> [NSValue] in
                let box = box.offsetBy(dx: -bounds.minX, dy: -bounds.minY)
                return [
                    CGPoint(x: box.minX, y: box.maxY), CGPoint(x: box.maxX, y: box.maxY),
                    CGPoint(x: box.minX, y: box.minY), CGPoint(x: box.maxX, y: box.minY),
                ].map(NSValue.init(cgPoint:))
            }
        }
        guard let label = entry.label else { return [shape] }
        shape.contents = mark.kind == .typo
            ? "\(label). \(ReviewWriter.correction(quote: mark.quote, comment: mark.comment))"
            : "\(label). \(mark.comment.trimmingCharacters(in: .whitespacesAndNewlines))"

        let width = CGFloat(label.count) * 4.8 + 5
        let edges = textEdges(for: mark)
        let first = mark.boxes.first ?? bounds
        let tag = DrawnAnnotation(.tag(label), ink: ink, bounds: CGRect(
            x: mark.place.column == 0 ? edges.lowerBound - width - 4 : edges.upperBound + 4,
            y: (mark.shape == .area ? bounds.maxY - 5.5 : first.midY) - 5.5,
            width: width, height: 11
        ))
        return [shape, tag]
    }

    private func textEdges(for mark: Mark) -> ClosedRange<CGFloat> {
        guard let reading, reading.pages.indices.contains(mark.place.page) else {
            return mark.bounds.minX...max(mark.bounds.minX, mark.bounds.maxX)
        }
        return reading.pages[mark.place.page].edges(ofColumn: mark.place.column)
    }

    // MARK: The list at the end

    private func list(of entries: [Entry], size: CGSize?) -> PDFDocument? {
        let text = NSMutableAttributedString()
        text.append(Self.styled("Review", size: 24, weight: .semibold, isSerif: true, after: 4))
        text.append(Self.styled(paper.title, size: 13, isSerif: true, after: 16))

        let summary = ReviewWriter.text(for: .summary, of: paper)
        if !summary.isEmpty {
            text.append(Self.styled("Summary", size: 13, weight: .semibold, before: 8, after: 5))
            text.append(Self.styled(summary, size: 10.5, after: 8))
        }
        for part in ReviewForm.Part.allCases {
            guard let kind = part.kind else { continue }
            append(entries.filter { $0.mark.kind == kind && !$0.mark.isForCommittee }, titled: part.name, to: text)
        }
        if options.includesCommittee {
            let note = paper.committeeNote.trimmingCharacters(in: .whitespacesAndNewlines)
            let marked = entries.filter(\.mark.isForCommittee)
            if !note.isEmpty || !marked.isEmpty {
                append(marked, titled: "Only for the committee", note: note, to: text)
            }
        }
        return PDFDocument(data: Self.pages(of: text, size: size ?? CGSize(width: 612, height: 792)))
    }

    private func append(_ entries: [Entry], titled title: String, note: String = "", to text: NSMutableAttributedString) {
        let entries = entries.filter { $0.label != nil }
        guard !entries.isEmpty || !note.isEmpty else { return }
        text.append(Self.styled(title, size: 13, weight: .semibold, before: 12, after: 5))
        if !note.isEmpty { text.append(Self.styled(note, size: 10.5, after: 5)) }
        for entry in entries {
            let line = Self.styled("\(entry.label ?? "")\t\(entry.text)", size: 10.5, after: 5, indent: 30)
            let label = NSRange(location: 0, length: (entry.label ?? "").utf16.count)
            line.addAttribute(Self.colorKey, value: entry.mark.kind.ink.cgColor, range: label)
            line.addAttribute(.font, value: UIFont.systemFont(ofSize: 10.5, weight: .bold), range: label)
            text.append(line)
        }
    }

    /// Core Text reads its own color key.
    private static let colorKey = NSAttributedString.Key(kCTForegroundColorAttributeName as String)

    private static func styled(
        _ string: String, size: CGFloat, weight: UIFont.Weight = .regular, isSerif: Bool = false,
        before: CGFloat = 0, after: CGFloat = 0, indent: CGFloat = 0
    ) -> NSMutableAttributedString {
        var font = UIFont.systemFont(ofSize: size, weight: weight)
        if isSerif, let serif = font.fontDescriptor.withDesign(.serif) { font = UIFont(descriptor: serif, size: size) }
        let style = NSMutableParagraphStyle()
        style.lineHeightMultiple = 1.15
        style.paragraphSpacingBefore = before
        style.paragraphSpacing = after
        style.headIndent = indent
        if indent > 0 { style.tabStops = [NSTextTab(textAlignment: .left, location: indent)] }
        return NSMutableAttributedString(string: string + "\n", attributes: [
            .font: font, .paragraphStyle: style, colorKey: UIColor.black.cgColor,
        ])
    }

    private static func pages(of text: NSAttributedString, size: CGSize) -> Data {
        let framesetter = CTFramesetterCreateWithAttributedString(text)
        let bounds = CGRect(origin: .zero, size: size)
        let margin = CGSize(width: size.width * 0.12, height: size.height * 0.09)
        return UIGraphicsPDFRenderer(bounds: bounds).pdfData { context in
            var start = 0
            while start < text.length {
                context.beginPage()
                let canvas = context.cgContext
                canvas.textMatrix = .identity
                canvas.translateBy(x: 0, y: size.height)
                canvas.scaleBy(x: 1, y: -1)
                let path = CGPath(rect: bounds.insetBy(dx: margin.width, dy: margin.height), transform: nil)
                let frame = CTFramesetterCreateFrame(framesetter, CFRange(location: start, length: 0), path, nil)
                CTFrameDraw(frame, canvas)
                let shown = CTFrameGetVisibleStringRange(frame).length
                guard shown > 0 else { break }
                start += shown
            }
        }
    }
}

/// Draws itself. PDFKit saves the drawing with the file, so every reader shows the same thing.
private final class DrawnAnnotation: PDFAnnotation {
    enum Drawing {
        /// The number of a comment, in the margin.
        case tag(String)
        /// A box around a figure or table.
        case frame
    }

    private let drawing: Drawing
    private let ink: UIColor

    init(_ drawing: Drawing, ink: UIColor, bounds: CGRect) {
        self.drawing = drawing
        self.ink = ink
        super.init(bounds: bounds, forType: .stamp, withProperties: nil)
        color = ink
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("Not used") }

    override func draw(with box: PDFDisplayBox, in context: CGContext) {
        context.saveGState()
        defer { context.restoreGState() }
        switch drawing {
        case .frame:
            context.addPath(CGPath(roundedRect: bounds.insetBy(dx: 1, dy: 1), cornerWidth: 4, cornerHeight: 4, transform: nil))
            context.setStrokeColor(ink.cgColor)
            context.setLineWidth(1.3)
            context.strokePath()
        case .tag(let label):
            context.addPath(CGPath(roundedRect: bounds, cornerWidth: 3, cornerHeight: 3, transform: nil))
            context.setFillColor(ink.cgColor)
            context.fillPath()
            let line = CTLineCreateWithAttributedString(NSAttributedString(string: label, attributes: [
                .font: UIFont.systemFont(ofSize: 7.5, weight: .bold),
                NSAttributedString.Key(kCTForegroundColorAttributeName as String): UIColor.white.cgColor,
            ]))
            let width = CTLineGetTypographicBounds(line, nil, nil, nil)
            context.textMatrix = .identity
            context.textPosition = CGPoint(x: bounds.midX - width / 2, y: bounds.midY - 2.7)
            CTLineDraw(line, context)
        }
    }
}

private extension UIColor {
    /// The color of thin ink on white paper.
    var paler: UIColor {
        var (red, green, blue, alpha): (CGFloat, CGFloat, CGFloat, CGFloat) = (0, 0, 0, 0)
        getRed(&red, green: &green, blue: &blue, alpha: &alpha)
        func pale(_ value: CGFloat) -> CGFloat { 1 - 0.3 * (1 - value) }
        return UIColor(red: pale(red), green: pale(green), blue: pale(blue), alpha: 1)
    }
}
