import CoreGraphics
import Foundation

/// One word and where it sits on the page. Page space, y grows upward.
struct Word: Hashable, Sendable {
    var text: String
    var box: CGRect
}

struct TextLine: Sendable {
    var words: [Word]
    var box: CGRect
    var column = 0
    var text: String { words.map(\.text).joined(separator: " ") }
}

/// What is printed where on one page: words, lines in reading order, columns
/// and the line numbers that review copies carry in the margin.
struct PageLayout: Sendable {
    /// A column of printed line numbers, from top to bottom.
    struct NumberStrip: Sendable {
        var isLeft: Bool
        var marks: [(number: Int, y: CGFloat)]
    }

    var bounds: CGRect
    var lines: [TextLine]
    var gutter: CGFloat?
    var strips: [NumberStrip]
    /// Distance between two lines of body text.
    var pitch: CGFloat

    var hasTwoColumns: Bool { gutter != nil }

    init(words: [Word], bounds: CGRect) {
        self.bounds = bounds
        let (strips, body) = Self.takeOutLineNumbers(words)
        let gutter = Self.gutter(of: body, in: bounds)
        var lines = Self.lines(from: body, gutter: gutter)
        for index in lines.indices {
            lines[index].column = Self.column(of: lines[index].box, gutter: gutter)
        }
        lines.sort {
            if $0.column != $1.column { return $0.column < $1.column }
            if abs($0.box.midY - $1.box.midY) > 1 { return $0.box.midY > $1.box.midY }
            return $0.box.minX < $1.box.minX
        }
        self.lines = lines
        self.gutter = gutter
        self.strips = strips
        self.pitch = Self.pitch(of: lines)
    }

    // MARK: Asking about the page

    static func column(of box: CGRect, gutter: CGFloat?) -> Int {
        guard let gutter else { return 0 }
        if box.minX < gutter - 6, box.maxX > gutter + 6 { return 0 }
        return box.midX > gutter ? 1 : 0
    }

    /// Left and right edge of the text in a column.
    func edges(ofColumn column: Int) -> ClosedRange<CGFloat> {
        let own = lines.filter { $0.column == column && $0.words.count > 2 }
            .filter { line in gutter.map { !(line.box.minX < $0 - 6 && line.box.maxX > $0 + 6) } ?? true }
        guard !own.isEmpty else { return bounds.minX...bounds.maxX }
        let left = own.map(\.box.minX).sorted()[own.count / 20]
        let right = own.map(\.box.maxX).sorted()[own.count - 1 - own.count / 20]
        return left...max(left, right)
    }

    /// The printed line number next to a height on the page.
    func lineNumber(at y: CGFloat, column: Int) -> Int? {
        guard !strips.isEmpty else { return nil }
        let wantsLeft = !(hasTwoColumns && column == 1)
        let strip = strips.first { $0.isLeft == wantsLeft } ?? strips[0]
        guard let first = strip.marks.first, let last = strip.marks.last else { return nil }
        if y >= first.y || y <= last.y {
            // A line or two past the numbers that were found: count on from the nearest one.
            let end = y >= first.y ? first : last
            let step = (first.y - last.y) / CGFloat(max(last.number - first.number, 1))
            let interval = (last.number - first.number) / max(strip.marks.count - 1, 1)
            let lines = Int(((end.y - y) / max(step, 0.01)).rounded())
            return abs(lines) <= max(interval, 2) ? max(end.number + lines, 1) : end.number
        }
        for (upper, lower) in zip(strip.marks, strip.marks.dropFirst()) where y <= upper.y && y >= lower.y {
            let share = (upper.y - y) / max(upper.y - lower.y, 0.01)
            return upper.number + Int((share * CGFloat(lower.number - upper.number)).rounded())
        }
        return nil
    }

    func isWide(_ line: TextLine) -> Bool {
        let edges = edges(ofColumn: line.column)
        return line.words.count > 4 && line.box.width > 0.8 * (edges.upperBound - edges.lowerBound)
    }

    // MARK: Building the layout

    private static func overlap(_ a: CGRect, _ b: CGRect) -> CGFloat {
        let shared = min(a.maxY, b.maxY) - max(a.minY, b.minY)
        return shared / max(min(a.height, b.height), 0.01)
    }

    /// Finds numbers that climb down one edge of the page with nothing beyond them.
    private static func takeOutLineNumbers(_ words: [Word]) -> ([NumberStrip], [Word]) {
        func number(_ word: Word) -> Int? {
            guard word.text.count <= 4, word.text.allSatisfy({ $0.isASCII && $0.isNumber }) else { return nil }
            return Int(word.text)
        }
        let body = words.filter { number($0) == nil && $0.text.count > 1 }
        guard body.count >= 20 else { return ([], words) }
        let left = body.map(\.box.minX).sorted()[body.count / 50]
        let right = body.map(\.box.maxX).sorted()[body.count - 1 - body.count / 50]

        var strips: [NumberStrip] = []
        var used: Set<Word> = []
        for isLeft in [true, false] {
            let found = words
                .filter { number($0) != nil && (isLeft ? $0.box.maxX <= left + 1 : $0.box.minX >= right - 1) }
                .sorted { $0.box.midY > $1.box.midY }
            guard found.count >= 3 else { continue }
            let values = found.compactMap(number)
            let steps = zip(values.dropFirst(), values).map { $0 - $1 }
            let usual = steps.sorted()[steps.count / 2]
            guard usual > 0, steps.filter({ $0 == usual }).count * 5 >= steps.count * 4 else { continue }
            strips.append(NumberStrip(isLeft: isLeft, marks: zip(values, found).map { ($0, $1.box.midY) }))
            used.formUnion(found)
        }
        return (strips, words.filter { !used.contains($0) })
    }

    /// The empty strip between two columns, or nil on a one-column page.
    private static func gutter(of words: [Word], in bounds: CGRect) -> CGFloat? {
        func crossing(_ x: CGFloat) -> Int { words.count(where: { $0.box.minX < x && $0.box.maxX > x }) }
        var best: (count: Int, x: CGFloat)?
        for step in 0...40 {
            let x = bounds.minX + bounds.width * (0.4 + 0.2 * CGFloat(step) / 40)
            let count = max(crossing(x - 4), crossing(x), crossing(x + 4))
            let isCloser = best.map { abs(x - bounds.midX) < abs($0.x - bounds.midX) } ?? true
            if best == nil || count < best!.count || (count == best!.count && isCloser) { best = (count, x) }
        }
        guard let best else { return nil }
        let before = words.count(where: { $0.box.maxX <= best.x + 0.5 })
        let after = words.count(where: { $0.box.minX >= best.x - 0.5 })
        let smaller = min(before, after)
        return smaller >= 40 && best.count * 10 < smaller ? best.x : nil
    }

    private static func lines(from words: [Word], gutter: CGFloat?) -> [TextLine] {
        var lines: [TextLine] = []
        for word in words.sorted(by: { $0.box.minX < $1.box.minX }) {
            var best: (index: Int, overlap: CGFloat)?
            for (index, line) in lines.enumerated() {
                let gap = word.box.minX - line.box.maxX
                let height = max(word.box.height, line.box.height, 1)
                guard gap > -3, gap < 1.3 * height else { continue }
                if let gutter, line.box.maxX <= gutter + 0.5, word.box.minX >= gutter - 0.5, gap > 0.55 * height { continue }
                let shared = overlap(line.box, word.box)
                if shared >= 0.5, shared >= best?.overlap ?? 0 { best = (index, shared) }
            }
            if let best {
                lines[best.index].words.append(word)
                lines[best.index].box = lines[best.index].box.union(word.box)
            } else {
                lines.append(TextLine(words: [word], box: word.box))
            }
        }
        return lines
    }

    private static func pitch(of lines: [TextLine]) -> CGFloat {
        let long = lines.filter { $0.words.count > 4 }
        let steps = zip(long, long.dropFirst())
            .filter { $0.column == $1.column }
            .map { $0.box.midY - $1.box.midY }
            .filter { $0 > 4 && $0 < 40 }
            .sorted()
        return steps.isEmpty ? 12 : steps[steps.count / 2]
    }
}
