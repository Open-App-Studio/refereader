import Foundation

/// Looks for phrases that make a review sound like the infamous Reviewer 2.
/// A plain word list: nothing is sent anywhere and nothing is rewritten.
enum ToneCheck {
    struct Finding: Hashable, Identifiable, Sendable {
        var phrase: String
        var advice: String
        var id: String { phrase }
    }

    private static let list: [(phrases: [String], advice: String)] = [
        (["the authors fail", "the authors failed", "the authors do not understand", "the authors don't understand",
          "the authors clearly", "the authors obviously", "the authors ignore", "the authors ignored"],
         "Talk about the paper instead of the people: “the paper does not show…”"),
        (["obviously", "of course", "needless to say", "everyone knows", "it is well known", "any expert"],
         "If it is obvious, a reference will settle it. If not, explain it."),
        (["not novel", "no novelty", "lacks novelty", "nothing new", "already been done"],
         "Name the earlier work and say what it already covers."),
        (["trivial", "too simple", "unsurprising", "not surprising"],
         "Simple can be good. Say what the reader does not learn from it."),
        (["native speaker"],
         "List the passages that are hard to follow. Who wrote them does not matter."),
        (["shit", "bullshit", "crap", "fuck", "fucking", "damn", "stupid", "idiot", "idiotic", "moron", "wtf", "dude", "sucks"],
         "Fine to think, not to send. Say what is wrong and what would fix it."),
        (["nonsense", "ridiculous", "sloppy", "lazy", "garbage", "waste of time", "laughable", "absurd", "careless"],
         "Say what is wrong and leave the judgment out."),
        (["should have cited my", "cite my work", "cite our work"],
         "Asking for your own work to be cited can reveal who you are."),
    ]

    static func findings(in paper: Paper) -> [Finding] {
        let comments = paper.marks.filter { !$0.isForCommittee }.map(\.comment)
        return findings(in: ([paper.summary] + comments).joined(separator: "\n"))
    }

    static func findings(in text: String) -> [Finding] {
        let text = text.replacingOccurrences(of: "’", with: "'")
        return list.compactMap { entry in
            for phrase in entry.phrases {
                let pattern = "\\b" + NSRegularExpression.escapedPattern(for: phrase) + "\\b"
                if let range = text.range(of: pattern, options: [.regularExpression, .caseInsensitive]) {
                    return Finding(phrase: String(text[range]), advice: entry.advice)
                }
            }
            return nil
        }
    }
}
