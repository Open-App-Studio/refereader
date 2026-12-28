import CoreGraphics
import Foundation
import PDFKit
import Testing
@testable import Refereader

private typealias Row = (text: String, x: CGFloat, y: CGFloat)

/// Lays out plain text with characters 5 points wide and 9 points high.
private func page(_ lines: [Row]) -> PageLayout {
    let words = lines.flatMap { line -> [Word] in
        var x = line.x
        return line.text.split(separator: " ").map { word in
            defer { x += CGFloat(word.count + 1) * 5 }
            return Word(text: String(word), box: CGRect(x: x, y: line.y, width: CGFloat(word.count) * 5, height: 9))
        }
    }
    return PageLayout(words: words, bounds: CGRect(x: 0, y: 0, width: 612, height: 792))
}

private let body = "we show that this simple method works well in most cases here"

/// Height of a line of text, counted from the top of the page.
private func height(_ line: Int) -> CGFloat { 700 - CGFloat(line) * 12 }

private func column(x: CGFloat, count: Int = 12) -> [Row] {
    (0..<count).map { line -> Row in (String(body.prefix(45)), x, height(line)) }
}

private func wide(x: CGFloat) -> [Row] {
    (0..<20).map { line -> Row in (body, x, height(line)) }
}

struct EngineTests {
    struct LayoutTests {
        @Test func readsTwoColumnsOneAfterTheOther() {
            let layout = page(column(x: 50) + column(x: 330))
            #expect(layout.hasTwoColumns)
            #expect(layout.lines.map(\.column) == Array(repeating: 0, count: 12) + Array(repeating: 1, count: 12))
        }

        @Test func oneColumnIsNotSplit() {
            let lines = (0..<20).map { line -> Row in
                (body + " and also " + String(repeating: "x", count: line % 7 + 1), 120, height(line))
            }
            #expect(!page(lines).hasTwoColumns)
        }

        @Test func readsLineNumbersOnBothSides() {
            let left = (0..<12).map { line -> Row in ("\(line + 1)", 25, height(line)) }
            let right = (0..<12).map { line -> Row in ("\(line + 59)", 575, height(line)) }
            let layout = page(column(x: 50) + column(x: 330) + left + right)
            #expect(layout.strips.count == 2)
            #expect(layout.lines.count == 24)
            #expect(layout.lineNumber(at: 704.5, column: 0) == 1)
            #expect(layout.lineNumber(at: 692.5, column: 1) == 60)
        }

        @Test func fillsInNumbersPrintedOnEveryFifthLine() {
            let numbers = [5, 10, 15].map { number -> Row in ("\(number)", 100, height(number - 1)) }
            let layout = page(wide(x: 126) + numbers)
            #expect(layout.lineNumber(at: height(6) + 4.5, column: 0) == 7)
        }

        @Test func joinsWordsSplitAtTheLineEnd() {
            #expect(PageLayout.quote([["the", "num-"], ["ber", "of"]]) == "the number of")
            #expect(PageLayout.quote([["a", "zero-"], ["knowledge", "proof"]]) == "a zero-knowledge proof")
        }
    }

    struct StrokeTests {
        private let layout = page(wide(x: 100))

        @Test func underliningPicksTheWordsAboveTheInk() throws {
            // "simple method" starts at character 18 and ends at 31.
            let y: CGFloat = 698
            let caught = try #require(layout.read([CGPoint(x: 190, y: y), CGPoint(x: 220, y: y - 1), CGPoint(x: 254, y: y)]))
            #expect(caught.quote == "simple method")
            #expect(caught.shape == .words)
        }

        @Test func aLineDownTheMarginPicksWholeLines() throws {
            let caught = try #require(layout.read([CGPoint(x: 92, y: 710), CGPoint(x: 93, y: 690), CGPoint(x: 92, y: 676)]))
            #expect(caught.shape == .lines)
            #expect(caught.boxes.count == 3)
        }

        private func circle(around center: CGPoint, width: CGFloat, height: CGFloat) -> [CGPoint] {
            (0...24).map { step -> CGPoint in
                let angle = Double(step) / 24 * 2 * Double.pi
                return CGPoint(x: center.x + width * CGFloat(cos(angle)), y: center.y + height * CGFloat(sin(angle)))
            }
        }

        @Test func aRingAroundTextIsThePassage() throws {
            let caught = try #require(layout.read(circle(around: CGPoint(x: 220, y: 668), width: 90, height: 40)))
            #expect(caught.shape == .words)
            // Whole lines between the first and the last one, not only what the ring encloses.
            #expect(caught.boxes.dropFirst().dropLast().allSatisfy { $0.minX == 100 })
        }

        @Test func aRingAroundAFigureIsAnArea() throws {
            let axis: [Row] = [("0", 150, 300), ("2", 150, 330), ("4", 150, 360), ("Validators", 230, 285)]
            let layout = page(wide(x: 100) + axis)
            let caught = try #require(layout.read(circle(around: CGPoint(x: 230, y: 330), width: 100, height: 55)))
            #expect(caught.shape == .area)
        }

        @Test func aSmallCirclePicksTheWord() throws {
            let circle = circle(around: CGPoint(x: 205, y: 704.5), width: 20, height: 9)
            let caught = try #require(layout.read(circle))
            #expect(caught.shape == .words)
            #expect(caught.quote == "simple")
        }

        @Test func touchingAWordPicksIt() throws {
            let caught = try #require(layout.read([CGPoint(x: 205, y: 703)]))
            #expect(caught.quote == "simple")
        }

        @Test func aFingerPicksTheWordsUnderIt() throws {
            // Over the lower half of the line, where a pencil would still mean the same words.
            let caught = try #require(layout.read([CGPoint(x: 192, y: 703), CGPoint(x: 250, y: 703)], underlines: false))
            #expect(caught.quote == "simple method")
        }

        @Test func stretchingRunsOverTheLineEndInBothDirections() throws {
            let start = CGPoint(x: 370, y: 704.5), end = CGPoint(x: 130, y: 692.5)
            let there = try #require(layout.words(from: start, to: end))
            let back = try #require(layout.words(from: end, to: start))
            #expect(there.quote == "cases here we show")
            #expect(there.boxes.count == 2)
            #expect(back.quote == there.quote)
        }

        @Test func onlyTheMarginAllowsDownwardStrokes() {
            #expect(layout.isMargin(CGPoint(x: 90, y: 690)))
            #expect(!layout.isMargin(CGPoint(x: 200, y: 690)))
        }

        @Test func inkFarFromTextCatchesNothing() {
            #expect(layout.read([CGPoint(x: 100, y: 100), CGPoint(x: 200, y: 100)]) == nil)
        }
    }

    struct HeadingTests {
        @Test(arguments: [
            ("1 Introduction", [], true),
            ("2 Background", [1], true),
            ("2.1 Light Clients", [2], true),
            ("3 System Design", [2, 2], true),
            ("II. EVALUATION", [1, 2], true),
            ("B. Setup", [2, 1], true),
            ("7 Figures were removed", [2], false),
            ("4.1 Safety", [2], false),
        ])
        func followsFromTheOneBefore(text: String, current: [Int], expected: Bool) throws {
            #expect(try #require(HeadingNumber(text)).follows(current) == expected)
        }

        @Test func ordinarySentencesAreNotHeadings() {
            #expect(HeadingNumber("3 of them failed") == nil)
            #expect(HeadingNumber("A light client stores") == nil)
        }
    }

    struct ReviewTextTests {
        private func mark(_ kind: Mark.Kind, _ comment: String, line: Int, quote: String = "", section: String = "3.2") -> Mark {
            Mark(kind: kind, shape: .words, boxes: [CGRect(x: 60, y: 700 - Double(line), width: 40, height: 9)], quote: quote,
                 place: Place(page: 0, section: .init(number: section, title: "Design"), lines: line...line), comment: comment)
        }

        private var paper: Paper {
            var paper = Paper(title: "Skipping Stones", pageCount: 2, numbering: .running)
            paper.summary = "A light client."
            paper.insert(mark(.major, "No baseline.", line: 90))
            paper.insert(mark(.major, "No proof.", line: 12))
            paper.insert(mark(.typo, "receives", line: 93, quote: "recieves"))
            paper.insert(mark(.question, "", line: 40))
            return paper
        }

        @Test func majorPointsAreNumberedInReadingOrder() {
            let text = ReviewWriter.text(for: .major, of: paper)
            #expect(text == "W1. No proof. (Section 3.2, line 12)\n\nW2. No baseline. (Section 3.2, line 90)")
        }

        @Test func typosReadAsCorrections() {
            #expect(ReviewWriter.text(for: .typos, of: paper) == "- Section 3.2, line 93: “recieves” should be “receives”.")
        }

        @Test func emptyCommentsStayOutAndAreReported() {
            #expect(ReviewWriter.text(for: .questions, of: paper).isEmpty)
            #expect(ReviewWriter.reminders(for: paper).contains { $0.text.hasPrefix("1 mark has no comment") })
        }

        @Test func committeeNotesNeverReachTheAuthors() {
            var paper = paper
            var secret = mark(.major, "I know this group.", line: 5)
            secret.isForCommittee = true
            paper.insert(secret)
            for form in ReviewForm.presets {
                for box in form.boxes where !box.isForCommittee {
                    #expect(!ReviewWriter.text(for: box, of: paper).contains("I know this group"))
                }
            }
            #expect(ReviewWriter.text(for: .committee, of: paper).contains("I know this group"))
        }

        @Test func sharedTextLeavesCommitteeNotesOutUnlessAsked() {
            var paper = Paper(title: "A Paper", pageCount: 1)
            paper.summary = "A summary."
            paper.committeeNote = "Between us."
            var secret = mark(.major, "Only for the chair.", line: 3)
            secret.isForCommittee = true
            paper.marks = [secret, mark(.major, "For everyone.", line: 9)]
            for form in ReviewForm.presets {
                paper.form = form
                let open = ReviewWriter.fullText(of: paper)
                #expect(open.contains("A summary.") && open.contains("For everyone."))
                #expect(!open.contains("Between us.") && !open.contains("Only for the chair."))
                let everything = ReviewWriter.fullText(of: paper, includesCommittee: true)
                #expect(everything.contains("Between us.") && everything.contains("Only for the chair."))
            }
        }

        @Test func everyPresetTakesEveryPart() {
            #expect(ReviewForm.presets.allSatisfy { $0.leftOut.isEmpty })
        }

        @Test func withoutLineNumbersTheQuoteShowsTheSpot() {
            var paper = paper
            paper.numbering = .none
            paper.marks = [mark(.major, "Unclear.", line: 1, quote: "one two three four five six seven")]
            #expect(ReviewWriter.text(for: .major, of: paper)
                == "W1. Unclear. (Section 3.2, page 1, “one two three four five six…”)")
        }

        @Test func aPassageAcrossColumnsCountsWhereItBegins() {
            func mark(_ boxes: [CGRect]) -> Mark {
                Mark(kind: .major, shape: .words, boxes: boxes, quote: "", place: Place(page: 0))
            }
            let foot = CGRect(x: 50, y: 80, width: 200, height: 10)
            let acrossColumns = mark([foot, CGRect(x: 320, y: 700, width: 200, height: 10)])
            let middle = mark([CGRect(x: 200, y: 412, width: 50, height: 10), CGRect(x: 50, y: 400, width: 90, height: 10)])
            #expect(acrossColumns.start == foot)
            #expect(middle.start == middle.bounds)
            #expect(middle.isBefore(acrossColumns))
        }

        @Test func pointsCanBeReordered() {
            var paper = paper
            paper.move(.major, from: [1], to: 0)
            #expect(paper.marks(.major).map(\.comment) == ["No baseline.", "No proof."])
        }

        @Test func spotsReviewerTwo() {
            #expect(ToneCheck.findings(in: "This is obviously wrong.").map(\.phrase) == ["obviously"])
            #expect(ToneCheck.findings(in: "Check with a native speaker").count == 1)
            #expect(ToneCheck.findings(in: "Dude, this is crap.").map(\.phrase) == ["crap"])
            #expect(ToneCheck.findings(in: "The evaluation lacks a baseline.").isEmpty)
        }
    }

    /// Runs the whole way from a real PDF to a citation.
    struct SamplePaperTests {
        private let reading: PaperReading

        init() throws {
            let url = try #require(Bundle.main.url(forResource: "Sample", withExtension: "pdf"))
            reading = PaperReading(try #require(PDFDocument(url: url)))
        }

        private func place(of text: String, on page: Int) throws -> Place {
            let layout = reading.pages[page]
            let line = try #require(layout.lines.first { $0.text.contains(text) }, "“\(text)” is not on page \(page + 1)")
            let word = try #require(line.words.first { $0.text.contains(text.split(separator: " ")[0]) })
            let caught = try #require(layout.words(in: [word.box]))
            return reading.map.place(of: caught, on: page, layout: layout)
        }

        @Test func everyWordSitsWhereItIsPrinted() throws {
            let page = try #require(PDFDocument(url: Bundle.main.url(forResource: "Sample", withExtension: "pdf")!)?.page(at: 0))
            for word in page.words where word.text.count > 6 {
                let there = page.selection(for: word.box.insetBy(dx: 1, dy: 2))?.string ?? ""
                #expect(there.contains(word.text.prefix(4)), "“\(word.text)” is not at \(word.box)")
            }
        }

        @Test func readsTheTitleAndTheNumbers() {
            #expect(reading.title?.hasPrefix("Skipping Stones") == true)
            #expect(reading.map.numbering == .running)
            #expect(reading.pages.map(\.strips.count) == [2, 2])
        }

        @Test func findsEverySection() {
            #expect(reading.map.headings.compactMap(\.section.number) == [
                "1", "2", "2.1", "2.2", "3", "3.1", "3.2", "3.3", "4", "4.1", "4.2", "5", "5.1", "5.2", "5.3", "6", "7",
            ])
        }

        @Test func citesTheMisspelledWord() throws {
            #expect(try place(of: "recieves", on: 0).citation(.running) == "Section 3.2, line 93")
        }

        @Test func citesTablesAndFigures() throws {
            #expect(try place(of: "4.1", on: 1).object == "Table 1")
            #expect(try place(of: "Without folding", on: 1).object == "Figure 1")
        }
    }

    struct OverlayTests {
        /// The upper left corner of the page as printed, for every way a page can be turned.
        @MainActor @Test(arguments: [
            (0, CGPoint(x: 0, y: 0)), (90, CGPoint(x: 1600, y: 0)), (180, CGPoint(x: 1200, y: 1600)), (270, CGPoint(x: 0, y: 1200)),
        ])
        func marksFollowATurnedPage(rotation: Int, corner: CGPoint) {
            let box = CGRect(x: 10, y: 20, width: 600, height: 800)
            let size = rotation % 180 == 0 ? CGSize(width: 1200, height: 1600) : CGSize(width: 1600, height: 1200)
            let place = MarkOverlay.placement(of: box, rotation: rotation, in: size)
            #expect(CGPoint(x: box.minX, y: box.maxY).applying(place) == corner)
            #expect(box.applying(place) == CGRect(origin: .zero, size: size))
        }
    }

    /// The same engine on the two other common layouts, with filler text.
    struct OtherLayoutTests {
        private func read(_ name: String) throws -> PaperReading {
            let url = try #require(Bundle(for: Marker.self).url(forResource: name, withExtension: "pdf"))
            return PaperReading(try #require(PDFDocument(url: url)))
        }

        @Test func readsAnIEEEPaper() throws {
            let reading = try read("IEEE")
            #expect(reading.title == "A Paper in the IEEE Style")
            #expect(reading.map.numbering == .none)
            #expect(reading.pages.map(\.hasTwoColumns) == [true, true])
            #expect(reading.map.headings.compactMap(\.section.number) == ["I", "I-A", "I-B", "II", "II-A", "III"])
            #expect(reading.map.captions.map(\.label) == ["Figure 1", "Table I"])
        }

        @Test func readsASpringerPaper() throws {
            let reading = try read("Springer")
            #expect(reading.map.numbering == .perPage)
            let lastLines = reading.pages.map { $0.lineNumber(at: $0.lines.last?.box.midY ?? 0, column: 0) }
            #expect(lastLines == [35, 30, 37, 17])
            #expect(reading.pages.map(\.hasTwoColumns) == [false, false, false, false])
            #expect(reading.map.headings.compactMap(\.section.number) == ["1", "1.1", "1.2", "2", "2.1", "3"])
            #expect(reading.map.captions.map(\.label) == ["Figure 1", "Table 1"])
        }

        @Test func readsAPaperWithEveryFifthLineNumbered() throws {
            let reading = try read("Plain")
            #expect(reading.map.numbering == .running)
            let heading = try #require(reading.map.headings.first { $0.section.number == "1.2" })
            let layout = reading.pages[heading.spot.page]
            #expect(layout.lineNumber(at: heading.spot.y - 6, column: 0) == 45)
        }
    }

    struct ExportTests {
        private let source = Bundle.main.url(forResource: "Sample", withExtension: "pdf")!

        private func export(_ options: MarkedPDF.Options) async throws -> PDFDocument {
            var paper = Paper(title: "Skipping Stones: A Sample/Paper", pageCount: 2, numbering: .running)
            paper.summary = "A light client."
            func mark(_ kind: Mark.Kind, _ comment: String, y: CGFloat) -> Mark {
                Mark(kind: kind, shape: .words, boxes: [CGRect(x: 60, y: y, width: 80, height: 9)], quote: "words",
                     place: Place(page: 0, lines: 14...14), comment: comment)
            }
            paper.insert(mark(.major, "No baseline.", y: 500))
            paper.insert(mark(.question, "", y: 480))
            var secret = mark(.minor, "I know this group.", y: 460)
            secret.isForCommittee = true
            paper.insert(secret)
            paper.committeeNote = "Reject quietly."

            let folder = URL.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
            let copy = MarkedPDF(paper: paper, reading: nil, options: options)
            let file = try await copy.write(from: source, to: folder)
            #expect(file.lastPathComponent == "Skipping Stones A Sample Paper - reviewed.pdf")
            return try #require(PDFDocument(url: file))
        }

        private func everything(in document: PDFDocument) -> String {
            let notes = (0..<document.pageCount).compactMap { document.page(at: $0) }.flatMap(\.annotations).compactMap(\.contents)
            return ([document.string ?? ""] + notes).joined(separator: "\n")
        }

        @Test func carriesCommentsAndAList() async throws {
            let before = try Data(contentsOf: source)
            let document = try await export(.init())
            #expect(document.pageCount == 3)
            let notes = try #require(document.page(at: 0)).annotations.compactMap(\.contents)
            #expect(notes.contains("W1. No baseline."))
            let list = try #require(document.page(at: 2)?.string)
            #expect(list.contains("A light client.") && list.contains("W1"))
            #expect(try Data(contentsOf: source) == before)
        }

        @Test func leavesCommitteeNotesOutUnlessAsked() async throws {
            let forAuthors = everything(in: try await export(.init()))
            #expect(!forAuthors.contains("I know this group") && !forAuthors.contains("Reject quietly"))
            let forCommittee = everything(in: try await export(.init(includesCommittee: true)))
            #expect(forCommittee.contains("I know this group") && forCommittee.contains("Reject quietly"))
        }
    }

    @MainActor
    struct LibraryTests {
        @Test func keepsTheReviewWhenThePaperIsDeleted() async throws {
            let folder = URL.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
            let sample = try #require(Bundle.main.url(forResource: "Sample", withExtension: "pdf"))
            let library = Library(folder: folder)
            let id = try #require(await library.add(sample))
            library.change(id) { $0.summary = "Good idea." }
            library.removeFile(of: id)

            #expect(!FileManager.default.fileExists(atPath: library.file(for: id).path(percentEncoded: false)))
            let again = Library(folder: folder)
            #expect(again.paper(id)?.summary == "Good idea.")
            #expect(again.paper(id)?.hasFile == false)
        }
    }
}

/// Finds the test bundle.
private final class Marker {}
