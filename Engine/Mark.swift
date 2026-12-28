import CoreGraphics
import Foundation

/// One marked spot in a paper and what the reviewer has to say about it.
struct Mark: Codable, Identifiable, Hashable, Sendable {
    /// Each kind has its own pen.
    enum Kind: String, Codable, CaseIterable, Identifiable, Sendable {
        case major, minor, typo, question, strength

        var id: Self { self }

        var name: String {
            switch self {
            case .major: "Major"
            case .minor: "Minor"
            case .typo: "Typo"
            case .question: "Question"
            case .strength: "Strength"
            }
        }

        var pluralName: String {
            switch self {
            case .major: "Major points"
            case .minor: "Minor points"
            case .typo: "Typos"
            case .question: "Questions"
            case .strength: "Strengths"
            }
        }

        var prompt: String {
            switch self {
            case .major: "What is the problem, and what would fix it?"
            case .minor: "What should change here?"
            case .typo: "What should it say?"
            case .question: "What do you need the authors to answer?"
            case .strength: "What works well here?"
            }
        }

        /// Shown next to the mark, so kinds can be told apart without color.
        var symbol: String {
            switch self {
            case .major: "exclamationmark"
            case .minor: "minus"
            case .typo: "character.cursor.ibeam"
            case .question: "questionmark"
            case .strength: "plus"
            }
        }
    }

    enum Shape: String, Codable, Sendable {
        case words, lines, area
    }

    var id = UUID()
    var kind: Kind
    var shape: Shape
    var boxes: [CGRect]
    var quote: String
    var place: Place
    var comment = ""
    /// Kept out of the text the authors see.
    var isForCommittee = false

    var bounds: CGRect { boxes.reduce(.null) { $0.union($1) } }

    /// Where the mark begins. Leaves out what runs on at the top of the next column.
    var start: CGRect {
        var start = CGRect.null
        for box in boxes {
            if !start.isNull, box.midY > start.maxY { break }
            start = start.union(box)
        }
        return start
    }

    var hasComment: Bool { !comment.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    /// Everything needs a comment except a typo, where the marked word already says something.
    var isFinished: Bool { hasComment || (kind == .typo && !quote.isEmpty) }

    func isBefore(_ other: Mark) -> Bool {
        if place.page != other.place.page { return place.page < other.place.page }
        if place.column != other.place.column { return place.column < other.place.column }
        return start.maxY > other.start.maxY
    }
}

/// Where a mark is, as a reviewer would say it.
struct Place: Codable, Hashable, Sendable {
    struct Section: Codable, Hashable, Sendable {
        var number: String?
        var title: String

        /// "Section 3.2", or the title when the heading has no number.
        var citation: String { number.map { "Section \($0)" } ?? title }
        var fullTitle: String { number.map { "\($0) \(title)" } ?? title }
    }

    /// Counted from zero.
    var page: Int
    var column = 0
    var section: Section?
    var lines: ClosedRange<Int>?
    var object: String?

    /// "Section 3.2, line 92", "Figure 1, page 2" or "Section II-A, page 2".
    func citation(_ numbering: LineNumbering) -> String {
        let page = "page \(page + 1)"
        if let object {
            return object.hasPrefix("Equation") && numbering != .none
                ? [object, lineText].compactMap(\.self).joined(separator: ", ")
                : "\(object), \(page)"
        }
        var parts = [section?.citation].compactMap(\.self)
        switch numbering {
        case .running: parts.append(lineText ?? page)
        case .perPage: parts += [page, lineText].compactMap(\.self)
        case .none: parts.append(page)
        }
        return parts.joined(separator: ", ")
    }

    private var lineText: String? {
        lines.map { $0.count == 1 ? "line \($0.lowerBound)" : "lines \($0.lowerBound)–\($0.upperBound)" }
    }
}
