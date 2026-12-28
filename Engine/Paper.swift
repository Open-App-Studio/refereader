import Foundation

/// A paper on the desk together with its review.
struct Paper: Codable, Identifiable, Hashable, Sendable {
    var id = UUID()
    var title: String
    var venue = ""
    var due: Date?
    var added = Date()
    var pageCount: Int
    var numbering = LineNumbering.none
    var marks: [Mark] = []
    var summary = ""
    var committeeNote = ""
    var form = ReviewForm.hotCRP
    var sent: Date?
    /// False once the reviewer has deleted the PDF and kept the review.
    var hasFile = true
    var lastPage = 0

    /// True once there is something to send.
    var hasReview: Bool {
        !marks.isEmpty || ![summary, committeeNote].allSatisfy { $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    }

    func marks(_ kind: Mark.Kind) -> [Mark] { marks.filter { $0.kind == kind } }

    /// Puts a new mark in reading order among its kind, without disturbing an order set by hand.
    mutating func insert(_ mark: Mark) {
        let index = marks.lastIndex { $0.kind == mark.kind && $0.isBefore(mark) }.map { $0 + 1 }
            ?? marks.firstIndex { $0.kind == mark.kind }
            ?? marks.endIndex
        marks.insert(mark, at: index)
    }

    /// Reorders the marks of one kind, for when the most important point should come first.
    mutating func move(_ kind: Mark.Kind, from source: IndexSet, to destination: Int) {
        let slots = marks.indices.filter { marks[$0].kind == kind }
        var own = slots.map { marks[$0] }
        let moving = source.sorted().map { own[$0] }
        let target = destination - source.count(where: { $0 < destination })
        for index in source.sorted(by: >) { own.remove(at: index) }
        own.insert(contentsOf: moving, at: target)
        for (slot, mark) in zip(slots, own) { marks[slot] = mark }
    }
}
