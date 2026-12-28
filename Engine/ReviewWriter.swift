import Foundation

/// Turns marks and comments into the text that goes into the review form.
enum ReviewWriter {
    /// The text for one box of the form.
    static func text(for box: ReviewForm.Box, of paper: Paper) -> String {
        let parts = ReviewForm.Part.allCases.filter(box.parts.contains)
        let written = parts.compactMap { part -> String? in
            let body = text(for: part, of: paper)
            guard !body.isEmpty else { return nil }
            return parts.count > 1 ? "\(part.name)\n\n\(body)" : body
        }
        return written.joined(separator: "\n\n\n")
    }

    /// The whole review with the box titles, for keeping or sending by email.
    static func fullText(of paper: Paper, includesCommittee: Bool = false) -> String {
        var paper = paper
        if !includesCommittee {
            paper.committeeNote = ""
            paper.marks.removeAll(where: \.isForCommittee)
            paper.form.boxes.removeAll { $0.parts == [.committee] }
        }
        let boxes = paper.form.boxes.map { box in
            let text = text(for: box, of: paper)
            return "\(box.title.uppercased())\n\n\(text.isEmpty ? "(empty)" : text)"
        }
        return ([paper.title] + boxes).joined(separator: "\n\n\n") + "\n"
    }

    static func text(for part: ReviewForm.Part, of paper: Paper) -> String {
        switch part {
        case .summary:
            return paper.summary.trimmingCharacters(in: .whitespacesAndNewlines)
        case .committee:
            let note = paper.committeeNote.trimmingCharacters(in: .whitespacesAndNewlines)
            let marks = paper.marks.filter { $0.isForCommittee && $0.isFinished }
                .map { "- " + line(for: $0, in: paper) }
                .joined(separator: "\n")
            return [note, marks].filter { !$0.isEmpty }.joined(separator: "\n\n")
        case .strengths, .major, .questions, .minor, .typos:
            guard let kind = part.kind else { return "" }
            let marks = paper.marks(kind).filter { !$0.isForCommittee && $0.isFinished }
            let lines = marks.enumerated().map { index, mark in
                (label(kind, index + 1).map { "\($0). " } ?? "- ") + line(for: mark, in: paper)
            }
            return lines.joined(separator: label(kind, 1) == nil ? "\n" : "\n\n")
        }
    }

    /// Authors answer point by point, so the points they answer get a name.
    static func label(_ kind: Mark.Kind, _ number: Int) -> String? {
        switch kind {
        case .strength: "S\(number)"
        case .major: "W\(number)"
        case .question: "Q\(number)"
        case .minor, .typo: nil
        }
    }

    static func line(for mark: Mark, in paper: Paper) -> String {
        let place = place(of: mark, in: paper)
        let comment = mark.comment.trimmingCharacters(in: .whitespacesAndNewlines)
        switch mark.kind {
        case .typo:
            return "\(place): \(correction(quote: mark.quote, comment: comment))"
        case .minor:
            return "\(place): \(comment)"
        case .major, .question, .strength:
            return "\(comment) (\(place))"
        }
    }

    static func correction(quote: String, comment: String) -> String {
        if comment.isEmpty { return "check “\(quote)”." }
        if quote.isEmpty { return comment }
        let isReplacement = comment.split(separator: " ").count <= quote.split(separator: " ").count + 3
        return isReplacement ? "“\(quote)” should be “\(comment)”." : "“\(quote)”: \(comment)"
    }

    /// Without printed line numbers the authors need a few words to find the spot.
    private static func place(of mark: Mark, in paper: Paper) -> String {
        let citation = mark.place.citation(paper.numbering)
        let place = citation.prefix(1).uppercased() + citation.dropFirst()
        guard paper.numbering == .none, mark.kind != .typo, mark.place.object == nil, !mark.quote.isEmpty else {
            return place
        }
        return "\(place), “\(opening(of: mark.quote))”"
    }

    static func opening(of quote: String, words limit: Int = 6) -> String {
        let words = quote.split(separator: " ")
        return words.count <= limit ? quote : words.prefix(limit).joined(separator: " ") + "…"
    }

    // MARK: Before sending

    struct Reminder: Hashable, Sendable {
        var text: String
        var marks: [UUID] = []
    }

    static func reminders(for paper: Paper) -> [Reminder] {
        var found: [Reminder] = []
        let empty = paper.marks.filter { !$0.isFinished }
        if !empty.isEmpty {
            let text = empty.count == 1
                ? "1 mark has no comment, so it is left out."
                : "\(empty.count) marks have no comment, so they are left out."
            found.append(Reminder(text: text, marks: empty.map(\.id)))
        }
        for part in paper.form.leftOut where !text(for: part, of: paper).isEmpty {
            found.append(Reminder(text: "No box in this form takes your \(part.name.lowercased())."))
        }
        if text(for: .summary, of: paper).isEmpty {
            found.append(Reminder(text: "The summary is empty."))
        }
        if paper.marks(.strength).isEmpty {
            found.append(Reminder(text: "You haven’t named a strength yet."))
        }
        return found
    }
}
