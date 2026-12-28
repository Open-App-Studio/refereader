import Observation
import PDFKit
import SwiftUI

/// One open paper: the pen in hand, the mark being written about and the way back.
@MainActor
@Observable
final class ReaderModel {
    struct Jump: Equatable {
        var mark: Mark.ID
        var id = UUID()
    }

    let id: Paper.ID
    private let library: Library

    private(set) var document: PDFDocument?
    private(set) var reading: PaperReading?

    /// The pen a finger draws with. Nil means fingers scroll.
    private(set) var pen: Mark.Kind?
    /// Apple Pencil always writes, with the pen used last.
    private(set) var lastPen: Mark.Kind = .major
    private(set) var hasSeenPencil = false

    private(set) var openMark: Mark.ID?
    /// True when the comment should get the keyboard right away.
    private(set) var wantsKeyboard = false
    /// Where the open mark is in the window.
    var anchor: CGRect?
    private(set) var jump: Jump?

    private var history: [[Mark]] = []
    @ObservationIgnored private var layouts: [Int: PageLayout] = [:]

    init(id: Paper.ID, library: Library) {
        self.id = id
        self.library = library
    }

    var paper: Paper? { library.paper(id) }
    var marks: [Mark] { paper?.marks ?? [] }
    var canUndo: Bool { !history.isEmpty }
    var activePen: Mark.Kind { pen ?? lastPen }

    /// With Apple Pencil around, fingers only scroll.
    var fingerDraws: Bool { pen != nil && !hasSeenPencil }

    func load() async {
        guard document == nil, paper?.hasFile == true else { return }
        document = PDFDocument(url: library.file(for: id))
        reading = await library.reading(for: id)
        fillInPlaces()
    }

    // MARK: Pens

    func pick(_ kind: Mark.Kind) {
        if pen == kind, !hasSeenPencil {
            pen = nil
        } else {
            pen = kind
            lastPen = kind
        }
    }

    func pickNext() {
        let kinds = Mark.Kind.allCases
        let next = (kinds.firstIndex(of: activePen)! + 1) % kinds.count
        pen = kinds[next]
        lastPen = kinds[next]
    }

    // MARK: Marks

    /// Turns a finished stroke into a mark. Returns false when it touched nothing.
    func finishStroke(_ points: [CGPoint], on page: Int, isPencil: Bool) -> Bool {
        if isPencil, !hasSeenPencil {
            hasSeenPencil = true
            pen = lastPen
        }
        guard let layout = layout(of: page), let caught = layout.read(points, underlines: isPencil) else { return false }
        add(caught, kind: activePen, page: page, layout: layout, keyboard: !isPencil)
        return true
    }

    /// What a stroke would mark if it ended now.
    func preview(_ points: [CGPoint], on page: Int, isPencil: Bool) -> Caught? {
        layout(of: page)?.read(points, underlines: isPencil)
    }

    func isMargin(_ point: CGPoint, on page: Int) -> Bool {
        layout(of: page)?.isMargin(point) ?? false
    }

    /// Moves one end of a mark, word by word.
    func stretch(_ mark: Mark.ID, from fixed: CGPoint, to moving: CGPoint) {
        guard let old = marks.first(where: { $0.id == mark }),
              let layout = layout(of: old.place.page),
              let caught = layout.words(from: fixed, to: moving), caught.boxes != old.boxes else { return }
        edit(mark) {
            $0.boxes = caught.boxes
            $0.quote = caught.quote
            $0.place = place(of: caught, on: old.place.page, layout: layout)
        }
    }

    func addSelection(_ kind: Mark.Kind, rects: [CGRect], on page: Int) {
        guard let layout = layout(of: page), let caught = layout.words(in: rects) else { return }
        lastPen = kind
        add(caught, kind: kind, page: page, layout: layout, keyboard: true)
    }

    private func add(_ caught: Caught, kind: Mark.Kind, page: Int, layout: PageLayout, keyboard: Bool) {
        let place = place(of: caught, on: page, layout: layout)
        let mark = Mark(kind: kind, shape: caught.shape, boxes: caught.boxes, quote: caught.quote, place: place)
        remember()
        library.change(id) { $0.insert(mark) }
        wantsKeyboard = keyboard
        openMark = mark.id
    }

    private func place(of caught: Caught, on page: Int, layout: PageLayout) -> Place {
        reading?.map.place(of: caught, on: page, layout: layout)
            ?? Place(page: page, column: caught.column, lines: caught.lines)
    }

    func mark(at point: CGPoint, on page: Int) -> Mark? {
        marks
            .filter { mark in mark.place.page == page && mark.boxes.contains { $0.insetBy(dx: -4, dy: -3).contains(point) } }
            .min { $0.bounds.width * $0.bounds.height < $1.bounds.width * $1.bounds.height }
    }

    func open(_ mark: Mark.ID?) {
        wantsKeyboard = false
        openMark = mark
        if mark == nil { anchor = nil }
    }

    func show(_ mark: Mark.ID) {
        open(mark)
        jump = Jump(mark: mark)
    }

    func setKind(_ kind: Mark.Kind, of mark: Mark.ID) {
        guard var changed = marks.first(where: { $0.id == mark }), changed.kind != kind else { return }
        remember()
        changed.kind = kind
        library.change(id) { paper in
            paper.marks.removeAll { $0.id == mark }
            paper.insert(changed)
        }
    }

    func edit(_ mark: Mark.ID, _ change: (inout Mark) -> Void) {
        library.change(id) { paper in
            guard let index = paper.marks.firstIndex(where: { $0.id == mark }) else { return }
            change(&paper.marks[index])
        }
    }

    func remove(_ mark: Mark.ID) {
        remember()
        if openMark == mark { open(nil) }
        library.change(id) { $0.marks.removeAll { $0.id == mark } }
    }

    func undo() {
        guard let previous = history.popLast() else { return }
        // Bring marks back, but keep comments written since.
        let comments = Dictionary(uniqueKeysWithValues: marks.map { ($0.id, $0.comment) })
        library.change(id) { paper in
            paper.marks = previous.map { mark in
                var mark = mark
                mark.comment = comments[mark.id] ?? mark.comment
                return mark
            }
        }
        if let openMark, !marks.contains(where: { $0.id == openMark }) { open(nil) }
    }

    /// Keeps the marks as they are now, so the next change can be undone.
    func remember() {
        history.append(marks)
        if history.count > 50 { history.removeFirst() }
    }

    // MARK: Reading the page

    /// Left and right edge of the text in a column, for placing tags in the margin.
    func textEdges(on page: Int, column: Int) -> ClosedRange<CGFloat> {
        layout(of: page)?.edges(ofColumn: column) ?? 40...500
    }

    private func layout(of page: Int) -> PageLayout? {
        if let reading, reading.pages.indices.contains(page) { return reading.pages[page] }
        if let layout = layouts[page] { return layout }
        guard let paper = document?.page(at: page) else { return nil }
        let layout = PageLayout(words: paper.words, bounds: paper.bounds(for: .cropBox))
        layouts[page] = layout
        return layout
    }

    /// Marks made before the whole paper was read still need their section.
    private func fillInPlaces() {
        guard let reading else { return }
        library.change(id) { paper in
            paper.numbering = reading.map.numbering
            for index in paper.marks.indices where paper.marks[index].place.section == nil {
                let mark = paper.marks[index]
                guard reading.pages.indices.contains(mark.place.page) else { continue }
                let caught = Caught(
                    shape: mark.shape, boxes: mark.boxes, quote: mark.quote,
                    column: mark.place.column, lines: mark.place.lines
                )
                paper.marks[index].place = reading.map.place(
                    of: caught, on: mark.place.page, layout: reading.pages[mark.place.page]
                )
            }
        }
    }
}
