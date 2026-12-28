import PDFKit
import SwiftUI

/// The paper itself: scrolls with a finger, takes ink from a pen.
struct PaperView: UIViewRepresentable {
    let model: ReaderModel
    let document: PDFDocument
    var marks: [Mark]
    var openMark: Mark.ID?
    var pen: Mark.Kind
    var fingerDraws: Bool
    var jump: ReaderModel.Jump?

    func makeCoordinator() -> Coordinator { Coordinator(model) }

    func makeUIView(context: Context) -> MarkingPDFView {
        let view = MarkingPDFView()
        view.backgroundColor = Desk.uiColor
        view.displayMode = .singlePageContinuous
        view.displaysPageBreaks = true
        view.pageBreakMargins = UIEdgeInsets(top: 10, left: 12, bottom: 10, right: 12)
        // Before the document, or the first pages get no marks.
        view.pageOverlayViewProvider = context.coordinator
        view.document = document
        view.autoScales = true
        context.coordinator.attach(to: view)
        return view
    }

    func updateUIView(_ view: MarkingPDFView, context: Context) {
        view.inkColor = pen.ink
        view.fingerDraws = fingerDraws
        context.coordinator.show(marks, openMark: openMark, jump: jump)
    }

    @MainActor
    final class Coordinator: NSObject, @preconcurrency PDFPageOverlayViewProvider {
        private let model: ReaderModel
        private weak var view: MarkingPDFView?
        private var overlays: [PDFPage: MarkOverlay] = [:]
        private var marks: [Mark] = []
        private var openMark: Mark.ID?
        private var lastJump: ReaderModel.Jump?

        init(_ model: ReaderModel) { self.model = model }

        func attach(to view: MarkingPDFView) {
            self.view = view
            view.onStroke = { [weak self] points, page, isPencil in
                guard let self, let document = view.document else { return false }
                return model.finishStroke(points, on: document.index(for: page), isPencil: isPencil)
            }
            view.onPreview = { [weak self] points, page, isPencil in
                guard let self, let document = view.document else { return nil }
                return model.preview(points, on: document.index(for: page), isPencil: isPencil)
            }
            view.onTap = { [weak self] point, page, isPencil in
                guard let self, let document = view.document else { return }
                let index = document.index(for: page)
                if let mark = model.mark(at: point, on: index) {
                    model.open(mark.id)
                } else if model.openMark != nil {
                    model.open(nil)
                } else if isPencil || model.fingerDraws {
                    // A pen that only touches a word marks that word.
                    _ = model.finishStroke([point], on: index, isPencil: isPencil)
                }
            }
            view.isMargin = { [weak self] point, page in
                guard let self, let document = view.document else { return false }
                return model.isMargin(point, on: document.index(for: page))
            }
            view.onStretch = { [weak self] fixed, moving in
                guard let self, let openMark else { return }
                if let moving { model.stretch(openMark, from: fixed, to: moving) } else { model.remember() }
            }
            view.textEdges = model.textEdges(on: 0, column: 0)
            view.onSelection = { [weak self] kind, selection in
                guard let self, let document = view.document, let page = selection.pages.first else { return }
                let rects = selection.selectionsByLine().filter { $0.pages.contains(page) }.map { $0.bounds(for: page) }
                model.addSelection(kind, rects: rects, on: document.index(for: page))
            }
            view.onNextPen = { [weak self] in self?.model.pickNext() }
            view.onMove = { [weak self] in self?.updateAnchor() }
            NotificationCenter.default.addObserver(self, selector: #selector(zoomed), name: .PDFViewScaleChanged, object: view)
        }

        @objc private func zoomed() { overlays.values.forEach { $0.sharpen() } }

        // MARK: Marks on the page

        func pdfView(_ view: PDFView, overlayViewFor page: PDFPage) -> UIView? {
            if let overlay = overlays[page] { return overlay }
            let overlay = MarkOverlay(page: page)
            overlays[page] = overlay
            overlay.items = items(on: page)
            return overlay
        }

        func pdfView(_ pdfView: PDFView, willEndDisplayingOverlayView overlayView: UIView, for page: PDFPage) {
            overlays[page] = nil
        }

        private func items(on page: PDFPage) -> [MarkOverlay.Item] {
            guard let index = page.document?.index(for: page) else { return [] }
            return marks.filter { $0.place.page == index }.map {
                .init(mark: $0, isSelected: $0.id == openMark, textEdges: model.textEdges(on: index, column: $0.place.column))
            }
        }

        func show(_ marks: [Mark], openMark: Mark.ID?, jump: ReaderModel.Jump?) {
            guard let view, let document = view.document else { return }
            self.openMark = openMark
            self.marks = marks
            for (page, overlay) in overlays { overlay.items = items(on: page) }

            if let jump, jump != lastJump, let mark = marks.first(where: { $0.id == jump.mark }),
               let page = document.page(at: mark.place.page) {
                lastJump = jump
                view.isSettling = false
                let edges = model.textEdges(on: mark.place.page, column: mark.place.column)
                let margin = MarkingPDFView.columnMargin
                view.go(to: CGRect(
                    x: edges.lowerBound - margin, y: mark.start.minY - 170,
                    width: edges.upperBound - edges.lowerBound + 2 * margin, height: mark.start.height + 340
                ), on: page)
            }
            // Not while SwiftUI is still updating the view.
            Task { self.updateAnchor() }
        }

        private func updateAnchor() {
            guard let view, let mark = marks.first(where: { $0.id == openMark }),
                  let page = view.document?.page(at: mark.place.page) else {
                if model.anchor != nil { model.anchor = nil }
                view?.placeHandles(on: nil, page: nil)
                return
            }
            view.placeHandles(on: mark, page: page)
            let rect = view.convert(view.convert(mark.start, from: page), to: nil)
            if model.anchor != rect { model.anchor = rect }
        }
    }
}

final class MarkingPDFView: PDFView, UIPencilInteractionDelegate {
    /// Points in page space. Returns whether the stroke caught anything.
    var onStroke: (([CGPoint], PDFPage, Bool) -> Bool)?
    var onTap: ((CGPoint, PDFPage, Bool) -> Void)?
    /// What the stroke would mark if it ended now.
    var onPreview: (([CGPoint], PDFPage, Bool) -> Caught?)?
    var isMargin: ((CGPoint, PDFPage) -> Bool)?
    /// One end of the open mark stays, the other moves. Nil means a drag is about to begin.
    var onStretch: ((CGPoint, CGPoint?) -> Void)?
    static let columnMargin: CGFloat = 18

    /// Left and right edge of the first column, to open at a readable size on a phone.
    var textEdges: ClosedRange<CGFloat>?
    var onSelection: ((Mark.Kind, PDFSelection) -> Void)?
    var onNextPen: (() -> Void)?
    var onMove: (() -> Void)?

    var inkColor = UIColor.red {
        didSet {
            ink.strokeColor = inkColor.cgColor
            preview.fillColor = inkColor.withAlphaComponent(0.28).cgColor
        }
    }
    var fingerDraws = false { didSet { stroke.fingerDraws = fingerDraws } }

    private let ink = CAShapeLayer()
    private let preview = CAShapeLayer()
    private var loupe: UITextLoupeSession?
    private let handles = [MarkHandle(isStart: true), MarkHandle(isStart: false)]
    private var fittedWidth: CGFloat = 0
    private var keyboardTop: CGFloat?
    /// The mark being written about, in this view.
    private var openMark: CGRect?
    private var openID: Mark.ID?
    private let stroke = StrokeRecognizer()
    private let tap = UITapGestureRecognizer()
    private let alongside = Alongside()
    private weak var scrollView: UIScrollView?
    var isSettling = false
    private var scrolling: NSKeyValueObservation?

    override init(frame: CGRect) {
        super.init(frame: frame)
        ink.fillColor = nil
        ink.lineWidth = 3
        ink.lineCap = .round
        ink.lineJoin = .round

        stroke.addTarget(self, action: #selector(strokeChanged))
        stroke.delegate = alongside
        stroke.isMargin = { [weak self] point in
            guard let self, let page = page(for: point, nearest: true) else { return false }
            return isMargin?(convert(point, to: page), page) ?? false
        }
        addGestureRecognizer(stroke)

        tap.addTarget(self, action: #selector(tapped))
        tap.delegate = alongside
        // iOS still calls a short stroke a tap, which would close the comment right after it opens.
        tap.require(toFail: stroke)
        addGestureRecognizer(tap)

        for handle in handles {
            handle.isHidden = true
            // A press instead of a pan, because a pan ignores the first few points of movement.
            let press = UILongPressGestureRecognizer(target: self, action: #selector(handleMoved))
            press.minimumPressDuration = 0
            handle.addGestureRecognizer(press)
            addSubview(handle)
        }

        NotificationCenter.default.addObserver(
            self, selector: #selector(keyboardMoved), name: UIResponder.keyboardWillChangeFrameNotification, object: nil
        )

        let pencil = UIPencilInteraction()
        pencil.delegate = self
        addInteraction(pencil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("Not used") }

    override func layoutSubviews() {
        super.layoutSubviews()
        for drawing in [preview, ink] {
            drawing.frame = bounds
            if drawing.superlayer == nil { layer.addSublayer(drawing) }
            drawing.zPosition = 1000
        }
        for handle in handles { handle.layer.zPosition = 1001 }
        if scrollView == nil, let found = subviews.lazy.compactMap({ $0 as? UIScrollView }).first {
            scrollView = found
            scrolling = found.observe(\.contentOffset) { [weak self] _, _ in
                MainActor.assumeIsolated { self?.onMove?() }
            }
            // The Pencil never scrolls. A finger scrolls whenever its movement is not a stroke.
            found.panGestureRecognizer.allowedTouchTypes = [UITouch.TouchType.direct, .indirectPointer]
                .map { NSNumber(value: $0.rawValue) }
            found.panGestureRecognizer.require(toFail: stroke)
        }
        if bounds.width != fittedWidth, bounds.width > 0, bounds.height > 0 {
            let isFirst = fittedWidth == 0
            fittedWidth = bounds.width
            if traitCollection.horizontalSizeClass == .compact { fitColumn(fromTop: isFirst) } else { autoScales = true }
        }
        onMove?()
    }

    /// A whole page on a phone is too small to touch a word, so one column fills the width instead.
    private func fitColumn(fromTop: Bool) {
        guard let textEdges, let page = currentPage ?? document?.page(at: 0) else { return }
        let margin = Self.columnMargin
        autoScales = false
        minScaleFactor = scaleFactorForSizeToFit
        maxScaleFactor = 6
        scaleFactor = bounds.width / (textEdges.upperBound - textEdges.lowerBound + 2 * margin)
        // PDFKit moves the page while the new size settles, which takes longer on a slow start.
        isSettling = true
        for delay in [0, 0.1, 0.3, 0.7, 1.2] {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
                self?.align(left: textEdges.lowerBound - margin, of: page, toTop: fromTop)
            }
        }
    }

    private func align(left: CGFloat, of page: PDFPage, toTop: Bool) {
        guard isSettling, let scrollView else { return }
        let distance = convert(CGPoint(x: left, y: 0), from: page).x
        if abs(distance) > 0.5 { scrollView.contentOffset.x = max(scrollView.contentOffset.x + distance, 0) }
        if toTop { scrollView.contentOffset.y = -scrollView.adjustedContentInset.top }
    }

    /// The first touch, or a jump to a mark, takes over from the opening position.
    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        if event?.type == .touches { isSettling = false }
        return super.hitTest(point, with: event)
    }

    @objc private func strokeChanged() {
        let points = stroke.points
        switch stroke.state {
        case .began, .changed:
            let caught = page(for: points[points.count / 2], nearest: true).flatMap { page in
                onPreview?(points.map { convert($0, to: page) }, page, stroke.isPencil).map { ($0, page) }
            }
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            ink.removeAllAnimations()
            preview.removeAllAnimations()
            // A finger hides its own ink, so the words light up instead.
            ink.opacity = stroke.isPencil || caught?.0.shape == .area ? 0.8 : 0.25
            ink.path = Self.path(points)
            preview.opacity = 1
            preview.path = caught.flatMap { caught, page in
                caught.shape == .area ? nil : path(around: caught.boxes, on: page)
            }
            CATransaction.commit()
            if !stroke.isPencil, let point = points.last { magnify(at: point) }
        case .ended:
            loupe?.invalidate()
            loupe = nil
            var isCaught = false
            if let page = page(for: points[points.count / 2], nearest: true) {
                isCaught = onStroke?(points.map { convert($0, to: page) }, page, stroke.isPencil) ?? false
            }
            if isCaught { UIImpactFeedbackGenerator(style: .light).impactOccurred() }
            fadeInk(over: isCaught ? 0.18 : 0.5)
        default:
            loupe?.invalidate()
            loupe = nil
            fadeInk(over: 0.1)
        }
    }

    /// Shows what is under the finger, above the finger.
    private func magnify(at point: CGPoint) {
        if let loupe {
            loupe.move(to: point, withCaretRect: .null, trackingCaret: false)
        } else {
            loupe = UITextLoupeSession.begin(at: point, fromSelectionWidgetView: nil, in: self)
        }
    }

    private func path(around boxes: [CGRect], on page: PDFPage) -> CGPath {
        let path = CGMutablePath()
        for box in boxes {
            path.addRoundedRect(in: convert(box, from: page).insetBy(dx: -2, dy: -1), cornerWidth: 3, cornerHeight: 3)
        }
        return path
    }

    // MARK: Handles

    /// Puts a handle on each end of a mark over words, and hides them for everything else.
    func placeHandles(on mark: Mark?, page: PDFPage?) {
        openMark = mark.flatMap { mark in page.map { convert(mark.bounds, from: $0) } }
        if mark?.id != openID {
            openID = mark?.id
            liftOpenMark()
        }
        guard let mark, let page, mark.shape == .words, let first = mark.boxes.first, let last = mark.boxes.last else {
            handles.forEach { $0.isHidden = true }
            return
        }
        for (handle, box) in zip(handles, [first, last]) {
            let rect = convert(box, from: page)
            handle.color = mark.kind.ink
            handle.isHidden = false
            handle.end = CGPoint(x: handle.isStart ? box.minX : box.maxX, y: box.midY)
            handle.page = page
            handle.place(at: CGPoint(x: handle.isStart ? rect.minX - 2 : rect.maxX + 2, y: rect.midY), lineHeight: rect.height)
        }
    }

    @objc private func handleMoved(_ press: UILongPressGestureRecognizer) {
        guard let handle = press.view as? MarkHandle, let page = handle.page,
              let other = handles.first(where: { $0 !== handle }) else { return }
        let finger = press.location(in: self)
        switch press.state {
        case .began:
            let end = convert(handle.end, from: page)
            handle.grip = CGSize(width: end.x - finger.x, height: end.y - finger.y)
            handle.fixed = CGPoint(x: other.end.x + (other.isStart ? 0.5 : -0.5), y: other.end.y)
            onStretch?(handle.fixed, nil)
        case .changed:
            let point = CGPoint(x: finger.x + handle.grip.width, y: finger.y + handle.grip.height)
            onStretch?(handle.fixed, convert(point, to: page))
            magnify(at: point)
        default:
            loupe?.invalidate()
            loupe = nil
        }
    }

    // MARK: Keyboard

    @objc private func keyboardMoved(_ note: Notification) {
        guard let window, let frame = note.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect else { return }
        let top = convert(window.convert(frame, from: window.screen.coordinateSpace), from: window).minY
        keyboardTop = top < bounds.maxY - 60 ? top : nil
        liftOpenMark()
    }

    /// Moves the page up when the keyboard would cover the mark being written about.
    private func liftOpenMark() {
        guard let scrollView, let keyboardTop, let openMark else { return }
        let hidden = openMark.maxY + 36 - keyboardTop
        let room = openMark.minY - safeAreaInsets.top - 150
        let lift = min(hidden, max(room, 0))
        guard lift > 0 else { return }
        scrollView.setContentOffset(CGPoint(x: scrollView.contentOffset.x, y: scrollView.contentOffset.y + lift), animated: true)
    }

    private func fadeInk(over duration: CFTimeInterval) {
        CATransaction.begin()
        CATransaction.setAnimationDuration(duration)
        ink.opacity = 0
        preview.opacity = 0
        CATransaction.commit()
    }

    private static func path(_ points: [CGPoint]) -> CGPath {
        let path = CGMutablePath()
        path.addLines(between: points)
        return path
    }

    @objc private func tapped(_ tap: UITapGestureRecognizer) {
        let point = tap.location(in: self)
        guard let page = page(for: point, nearest: true) else { return }
        onTap?(convert(point, to: page), page, stroke.isPencil)
    }

    // MARK: Pencil and the text selection menu

    func pencilInteraction(_ interaction: UIPencilInteraction, didReceiveTap tap: UIPencilInteraction.Tap) {
        onNextPen?()
    }

    func pencilInteraction(_ interaction: UIPencilInteraction, didReceiveSqueeze squeeze: UIPencilInteraction.Squeeze) {
        if squeeze.phase == .ended { onNextPen?() }
    }

    override func buildMenu(with builder: any UIMenuBuilder) {
        super.buildMenu(with: builder)
        guard let selection = currentSelection, selection.string?.isEmpty == false else { return }
        let actions = Mark.Kind.allCases.map { kind in
            UIAction(title: kind.name) { [weak self] _ in
                self?.onSelection?(kind, selection)
                self?.clearSelection()
            }
        }
        builder.insertSibling(UIMenu(title: "Mark", options: .displayInline, children: actions), beforeMenu: .standardEdit)
    }
}

/// Lets the tap that opens a mark work next to PDFView's own gestures.
/// A separate object, because PDFView claims to be a gesture delegate without implementing all of it.
private final class Alongside: NSObject, UIGestureRecognizerDelegate {
    func gestureRecognizer(
        _ recognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer
    ) -> Bool { recognizer is UITapGestureRecognizer }

    /// Handles move by themselves; dragging one is not a stroke.
    func gestureRecognizer(_ recognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        !(touch.view is MarkHandle)
    }
}

/// One end of a mark, to be dragged like the end of a text selection.
private final class MarkHandle: UIView {
    let isStart: Bool
    var color = UIColor.red { didSet { setNeedsDisplay() } }
    /// Where this end is on the page.
    var end = CGPoint.zero
    var page: PDFPage?
    /// The other end, while this one is dragged.
    var fixed = CGPoint.zero
    /// From the finger to the end of the mark, so the handle does not jump when touched.
    var grip = CGSize.zero
    private var lineHeight: CGFloat = 0

    init(isStart: Bool) {
        self.isStart = isStart
        super.init(frame: .zero)
        backgroundColor = .clear
        isAccessibilityElement = true
        accessibilityLabel = isStart ? "Start of the mark" : "End of the mark"
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("Not used") }

    /// Large enough for a finger, centered on the end of the line.
    func place(at point: CGPoint, lineHeight: CGFloat) {
        if lineHeight != self.lineHeight {
            self.lineHeight = lineHeight
            setNeedsDisplay()
        }
        bounds.size = CGSize(width: 44, height: max(lineHeight + 26, 44))
        center = point
    }

    override func draw(_ rect: CGRect) {
        let stem = CGRect(x: bounds.midX - 1, y: bounds.midY - lineHeight / 2 - 2, width: 2, height: lineHeight + 4)
        let knob: CGFloat = 11
        let y = isStart ? stem.minY - knob + 1 : stem.maxY - 1
        color.setFill()
        UIBezierPath(rect: stem).fill()
        UIBezierPath(ovalIn: CGRect(x: bounds.midX - knob / 2, y: y, width: knob, height: knob)).fill()
    }
}
