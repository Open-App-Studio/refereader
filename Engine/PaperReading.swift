import CoreGraphics
import Foundation
import PDFKit

/// Everything the app reads out of a PDF once, on the device.
struct PaperReading: Sendable {
    var pages: [PageLayout]
    var map: PaperMap
    var title: String?

    /// Reads the file away from the main thread, with its own copy of the document.
    static func read(_ url: URL) async -> PaperReading? {
        await Task.detached(priority: .userInitiated) {
            guard let document = PDFDocument(url: url) else { return nil }
            return PaperReading(document)
        }.value
    }

    init(_ document: PDFDocument) {
        pages = (0..<document.pageCount).compactMap { document.page(at: $0) }.map {
            PageLayout(words: $0.words, bounds: $0.bounds(for: .cropBox))
        }
        map = PaperMap(pages: pages)
        title = Self.title(of: document, firstPage: pages.first)
    }

    var hasText: Bool { pages.contains { !$0.lines.isEmpty } }

    /// The title in the file's properties if it looks like one, otherwise the largest text on page one.
    private static func title(of document: PDFDocument, firstPage: PageLayout?) -> String? {
        if let title = document.documentAttributes?[PDFDocumentAttribute.titleAttribute] as? String {
            let title = title.trimmingCharacters(in: .whitespacesAndNewlines)
            let isFileName = title.range(of: #"\.(tex|dvi|docx?|pdf|indd)$|^Microsoft Word|^untitled"#, options: [.regularExpression, .caseInsensitive]) != nil
            if title.split(separator: " ").count >= 3, !isFileName { return title }
        }
        return firstPage.flatMap(largestText)
    }

    static func largestText(on page: PageLayout) -> String? {
        let top = page.lines
            .filter { $0.box.midY > page.bounds.midY && $0.words.count > 1 }
            .sorted { $0.box.midY > $1.box.midY }
        guard let largest = top.map(\.box.height).max() else { return nil }
        guard let start = top.firstIndex(where: { $0.box.height > 0.88 * largest }) else { return nil }
        let title = top[start...].prefix { $0.box.height > 0.8 * largest }.prefix(4)
        let text = PageLayout.quote(title.map { $0.words.map(\.text) })
        return text.count > 8 ? text : nil
    }
}

extension PDFPage {
    /// Every word on the page with its box.
    ///
    /// The boxes come from selections, because `characterBounds(at:)` does not count
    /// characters the way `string` does and drifts further off with every line.
    var words: [Word] {
        guard let text = string as NSString?, let pattern = try? NSRegularExpression(pattern: #"\S+"#) else { return [] }
        let whole = NSRange(location: 0, length: text.length)
        let found = pattern.matches(in: text as String, range: whole).compactMap { match -> (NSRange, Word)? in
            guard let box = box(of: match.range) else { return nil }
            return (match.range, Word(text: text.substring(with: match.range), box: box))
        }
        guard let edges = Self.textEdges(of: found.map(\.1)) else { return found.map(\.1) }
        return found.flatMap { range, word in freeLineNumber(in: word, at: range, edges: edges) }
    }

    private func box(of range: NSRange) -> CGRect? {
        guard let box = selection(for: range)?.bounds(for: self), box.width > 0, box.height > 0 else { return nil }
        return box
    }

    /// The outermost left and right positions where several words line up.
    private static func textEdges(of words: [Word]) -> ClosedRange<CGFloat>? {
        let plain = words.filter { $0.text.count > 1 && !$0.text.contains(where: \.isNumber) }
        func linedUp(_ positions: [CGFloat]) -> [CGFloat] {
            Dictionary(grouping: positions) { $0.rounded() }.filter { $0.value.count >= 5 }.map(\.key)
        }
        // On a page where every last word has a number stuck to it, no right edge lines up.
        guard let left = linedUp(plain.map(\.box.minX)).min(),
              let right = linedUp(plain.map(\.box.maxX)).max() ?? plain.map(\.box.maxX).max(),
              left < right else { return nil }
        return left...right
    }

    /// PDFKit sometimes joins a printed line number to a word of its line, so "method" on line 4 becomes "method4".
    /// The box then reaches out of the text into the margin, which is how such a word is recognized.
    private func freeLineNumber(in word: Word, at range: NSRange, edges: ClosedRange<CGFloat>) -> [Word] {
        let isLeft = word.box.minX < edges.lowerBound - 3
        guard isLeft || word.box.maxX > edges.upperBound + 3 else { return [word] }

        let digits = word.text.reversed().prefix { $0.isASCII && $0.isNumber }.count
        guard (1...4).contains(digits) else { return [word] }
        let width = min(CGFloat(digits) * 4, 12)
        let number = Word(text: String(word.text.suffix(digits)), box: CGRect(
            x: isLeft ? min(word.box.minX, edges.lowerBound - 3 - width) : max(word.box.maxX - width, edges.upperBound + 3),
            y: word.box.midY - 3, width: width, height: 6
        ))
        guard digits < word.text.count else { return [number] }

        let rest = NSRange(location: range.location, length: range.length - digits)
        guard let box = box(of: rest) else { return [number] }
        return [Word(text: String(word.text.dropLast(digits)), box: box), number]
    }
}
