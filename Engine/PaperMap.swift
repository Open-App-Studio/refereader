import CoreGraphics
import Foundation

/// How a paper numbers its lines.
enum LineNumbering: String, Codable, Sendable {
    /// No numbers in the margin.
    case none
    /// One count through the whole paper, as in ACM review copies.
    case running
    /// Starts again on every page.
    case perPage
}

/// Headings, captions and line numbering of a whole paper.
struct PaperMap: Sendable {
    struct Spot: Sendable {
        var page: Int
        var column: Int
        var y: CGFloat

        func isBefore(_ other: Spot) -> Bool {
            if page != other.page { return page < other.page }
            if column != other.column { return column < other.column }
            return y > other.y
        }
    }

    struct Heading: Sendable {
        var spot: Spot
        var section: Place.Section
    }

    struct Caption: Sendable {
        var page: Int
        var column: Int
        var box: CGRect
        var label: String
        var isTable: Bool
    }

    var headings: [Heading] = []
    var captions: [Caption] = []
    var numbering = LineNumbering.none

    init(pages: [PageLayout]) {
        headings = Self.headings(in: pages)
        captions = Self.captions(in: pages)
        numbering = Self.numbering(of: pages)
    }

    /// The section a spot belongs to.
    func section(at spot: Spot) -> Place.Section? {
        headings.last { !spot.isBefore($0.spot) }?.section
    }

    /// Where a mark is, in the words a reviewer would use.
    func place(of caught: Caught, on page: Int, layout: PageLayout) -> Place {
        let box = caught.boxes.first ?? .zero
        // A mark on a heading itself belongs to that heading.
        let top = max(box.midY, box.maxY - layout.pitch)
        let spot = Spot(page: page, column: caught.column, y: top - 1)
        return Place(
            page: page,
            column: caught.column,
            section: section(at: spot),
            lines: caught.lines,
            object: object(for: caught, on: page, layout: layout)
        )
    }

    // MARK: Figures, tables and equations

    private func object(for caught: Caught, on page: Int, layout: PageLayout) -> String? {
        let box = caught.boxes.reduce(CGRect.null) { $0.union($1) }
        let here = captions.filter { $0.page == page && $0.box.minX < box.maxX && $0.box.maxX > box.minX }

        if let inside = here.first(where: { $0.box.intersects(box) }) { return inside.label }

        let marked = layout.lines.filter { $0.column == caught.column && $0.box.intersects(box) }
        let isParagraph = marked.contains(where: layout.isWide) || layout.lines.contains { line in
            line.column == caught.column && layout.isWide(line) && !here.contains { $0.box == line.box }
                && line.box.midY > box.maxY && line.box.minY - box.maxY < 0.8 * layout.pitch
        }
        if !isParagraph || caught.shape == .area {
            // Figures carry their caption below, tables above.
            let near = here.compactMap { caption -> (CGFloat, Caption)? in
                let gap = caption.isTable ? caption.box.minY - box.maxY : box.minY - caption.box.maxY
                guard gap > -2 * layout.pitch, gap < 260 else { return nil }
                let between = min(caption.box.midY, box.midY)...max(caption.box.midY, box.midY)
                let isBlocked = layout.lines.contains {
                    $0.column == caught.column && layout.isWide($0) && $0.box != caption.box
                        && between.contains($0.box.midY) && !$0.box.intersects(box)
                        && abs($0.box.midY - caption.box.midY) > 3 * layout.pitch
                }
                return isBlocked ? nil : (gap, caption)
            }
            if let nearest = near.min(by: { $0.0 < $1.0 }) { return nearest.1.label }
        }

        let equation = layout.lines.first { line in
            line.column == caught.column && line.words.count == 1
                && line.text.wholeMatch(of: #/\(\d{1,3}[a-z]?\)/#) != nil
                && line.box.midY < box.maxY + 2 && line.box.midY > box.minY - 2
        }
        if let equation, caught.boxes.count <= 6, !isParagraph {
            return "Equation " + equation.text.trimmingCharacters(in: CharacterSet(charactersIn: "()"))
        }
        return nil
    }

    private static func captions(in pages: [PageLayout]) -> [Caption] {
        pages.enumerated().flatMap { page, layout in
            layout.lines.compactMap { line -> Caption? in
                guard let match = line.text.firstMatch(
                    of: #/^(Figure|FIGURE|Fig\.|FIG\.|Table|TABLE|Algorithm|Listing)\s*(\d{1,3}|[IVX]{1,5})\s*([:.|]|$)/#
                ) else { return nil }
                let word = match.1.lowercased()
                let name = word.hasPrefix("fig") ? "Figure" : word.capitalized
                return Caption(
                    page: page, column: line.column, box: line.box,
                    label: "\(name) \(match.2)", isTable: name != "Figure"
                )
            }
        }
    }

    // MARK: Headings

    /// Headings are found by their numbers: each one has to follow from the one before.
    /// That keeps out table rows, lists and references that also start with a number.
    private static func headings(in pages: [PageLayout]) -> [Heading] {
        var found: [Heading] = []
        var current: [Int] = []
        for (page, layout) in pages.enumerated() {
            for line in layout.lines {
                let text = line.text.precomposedStringWithCompatibilityMapping
                let spot = Spot(page: page, column: line.column, y: line.box.maxY)
                if text.wholeMatch(of: #/(?i)(abstract|references|bibliography|acknowledge?ments?|appendix)\.?/#) != nil {
                    let title = text.trimmingCharacters(in: CharacterSet(charactersIn: "."))
                    found.append(Heading(spot: spot, section: .init(number: nil, title: title.capitalized)))
                    continue
                }
                guard text.count <= 100, !text.hasSuffix("."), !text.contains("..."), !text.contains(". . ."),
                      !layout.isWide(line) || text == text.uppercased(),
                      let heading = HeadingNumber(text), heading.follows(current) else { continue }
                let steps = heading.isLettered ? [current[0]] + heading.steps : heading.steps
                let label = heading.isLettered ? "\(HeadingNumber.roman(current[0]))-\(heading.label)" : heading.label
                current = steps
                found.append(Heading(spot: spot, section: .init(number: label, title: heading.title)))
            }
        }
        return found
    }

    private static func numbering(of pages: [PageLayout]) -> LineNumbering {
        let starts = pages.compactMap { $0.strips.first { $0.isLeft }?.marks.first?.number ?? $0.strips.first?.marks.first?.number }
        guard let first = starts.first else { return .none }
        return starts.count > 1 && starts[1] <= first ? .perPage : .running
    }
}

/// The number at the start of a heading: "3.2 Threat Model", "II. Evaluation" or "A. Setup".
struct HeadingNumber {
    var steps: [Int]
    var label: String
    var title: String
    var isLettered = false

    private static let numerals = ["I", "II", "III", "IV", "V", "VI", "VII", "VIII", "IX", "X", "XI", "XII"]

    static func roman(_ number: Int) -> String {
        numerals.indices.contains(number - 1) ? numerals[number - 1] : "\(number)"
    }

    init?(_ text: String) {
        if let match = text.wholeMatch(of: #/(\d{1,2}(?:\.\d{1,2}){0,3})\.?\s+([A-Z].*)/#) {
            label = String(match.1)
            title = String(match.2)
            steps = label.split(separator: ".").compactMap { Int($0) }
        } else if let match = text.wholeMatch(of: #/([IVX]{1,4})\.\s+([A-Z].*)/#),
                  let index = Self.numerals.firstIndex(of: String(match.1)) {
            label = String(match.1)
            title = String(match.2)
            steps = [index + 1]
        } else if let match = text.wholeMatch(of: #/([A-H])\.\s+([A-Z].*)/#),
                  let letter = String(match.1).unicodeScalars.first {
            label = String(match.1)
            title = String(match.2)
            steps = [Int(letter.value) - 64]
            isLettered = true
        } else {
            return nil
        }
    }

    func follows(_ current: [Int]) -> Bool {
        if isLettered {
            guard !current.isEmpty else { return false }
            return steps[0] == (current.count > 1 ? current[1] + 1 : 1)
        }
        if current.isEmpty { return steps == [1] }
        if steps.count == current.count + 1 { return Array(steps.dropLast()) == current && steps.last == 1 }
        guard steps.count <= current.count else { return false }
        let depth = steps.count - 1
        return Array(steps[..<depth]) == Array(current[..<depth]) && steps[depth] == current[depth] + 1
    }
}
