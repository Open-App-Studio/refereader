import Foundation

/// The boxes a conference or journal asks a reviewer to fill in.
struct ReviewForm: Codable, Hashable, Sendable {
    enum Part: String, Codable, CaseIterable, Identifiable, Sendable {
        case summary, strengths, major, questions, minor, typos, committee

        var id: Self { self }

        var name: String {
            switch self {
            case .summary: "Summary"
            case .strengths: "Strengths"
            case .major: "Major points"
            case .questions: "Questions"
            case .minor: "Minor points"
            case .typos: "Typos"
            case .committee: "Notes for the committee"
            }
        }

        var kind: Mark.Kind? {
            switch self {
            case .strengths: .strength
            case .major: .major
            case .questions: .question
            case .minor: .minor
            case .typos: .typo
            case .summary, .committee: nil
            }
        }
    }

    struct Box: Codable, Hashable, Identifiable, Sendable {
        var id = UUID()
        var title: String
        var parts: Set<Part>

        /// Text for the authors and text for the committee must not share a box.
        var isForCommittee: Bool { parts.contains(.committee) }
    }

    var name: String
    var boxes: [Box]

    /// Parts that would be lost because no box takes them.
    var leftOut: [Part] {
        Part.allCases.filter { part in !boxes.contains { $0.parts.contains(part) } }
    }

    static let hotCRP = ReviewForm(name: "HotCRP", boxes: [
        Box(title: "Paper summary", parts: [.summary]),
        Box(title: "Strengths", parts: [.strengths]),
        Box(title: "Weaknesses", parts: [.major]),
        Box(title: "Questions for the authors", parts: [.questions]),
        Box(title: "Detailed comments for the authors", parts: [.minor, .typos]),
        Box(title: "Comments for the committee", parts: [.committee]),
    ])

    static let easyChair = ReviewForm(name: "EasyChair", boxes: [
        Box(title: "Review", parts: [.summary, .strengths, .major, .questions, .minor, .typos]),
        Box(title: "Confidential remarks for the committee", parts: [.committee]),
    ])

    static let journal = ReviewForm(name: "Journal", boxes: [
        Box(title: "Comments to the authors", parts: [.summary, .strengths, .major, .questions, .minor, .typos]),
        Box(title: "Confidential comments to the editor", parts: [.committee]),
    ])

    static let presets = [hotCRP, easyChair, journal]
}
