import PDFKit
import UIKit

/// Draws the marks of one page on top of it. The PDF itself is never changed.
///
/// These are not PDF annotations, because PDFKit draws those at the resolution of the page
/// and enlarges the result, which looks coarse on a phone.
final class MarkOverlay: UIView {
    struct Item: Equatable {
        var mark: Mark
        var isSelected: Bool
        var textEdges: ClosedRange<CGFloat>
    }

    var items: [Item] = [] {
        didSet { if items != oldValue { redraw() } }
    }

    private let box: CGRect
    private let rotation: Int

    init(page: PDFPage) {
        box = page.bounds(for: .cropBox)
        rotation = page.rotation
        super.init(frame: CGRect(origin: .zero, size: box.size))
        isUserInteractionEnabled = false
        backgroundColor = .clear
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("Not used") }

    override func layoutSubviews() {
        super.layoutSubviews()
        redraw()
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        sharpen()
    }

    /// Follows the zoom, so that edges stay as sharp as the text.
    func sharpen() {
        guard window != nil, bounds.width > 0 else { return }
        let zoom = convert(bounds, to: nil).width / bounds.width
        let scale = min(max(traitCollection.displayScale * zoom, 1), 20)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for sublayer in layer.sublayers ?? [] where sublayer is CAShapeLayer { sublayer.contentsScale = scale }
        CATransaction.commit()
    }

    /// From page space, where y grows upward, to a view that shows the page.
    static func placement(of box: CGRect, rotation: Int, in size: CGSize) -> CGAffineTransform {
        let turns = ((rotation / 90) % 4 + 4) % 4
        let isSideways = turns % 2 == 1
        let scale = size.width / (isSideways ? box.height : box.width)
        let turned = switch turns {
        case 1: CGAffineTransform(a: 0, b: 1, c: 1, d: 0, tx: -box.minY, ty: -box.minX)
        case 2: CGAffineTransform(a: -1, b: 0, c: 0, d: 1, tx: box.maxX, ty: -box.minY)
        case 3: CGAffineTransform(a: 0, b: -1, c: -1, d: 0, tx: box.maxY, ty: box.maxX)
        default: CGAffineTransform(a: 1, b: 0, c: 0, d: -1, tx: -box.minX, ty: box.maxY)
        }
        return turned.concatenating(CGAffineTransform(scaleX: scale, y: scale))
    }

    private func redraw() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer.sublayers?.forEach { $0.removeFromSuperlayer() }
        if bounds.width > 0 {
            var place = Self.placement(of: box, rotation: rotation, in: bounds.size)
            let unit = hypot(place.a, place.b)
            for item in items { draw(item, &place, unit) }
        }
        CATransaction.commit()
        sharpen()
    }

    private func draw(_ item: Item, _ place: inout CGAffineTransform, _ unit: CGFloat) {
        let mark = item.mark
        let ink = mark.kind.ink
        let tag = tag(of: item)

        func add(_ path: CGPath, fill: UIColor? = nil, stroke: UIColor? = nil, width: CGFloat = 0) {
            let shape = CAShapeLayer()
            shape.path = path.copy(using: &place)
            shape.fillColor = fill?.cgColor
            shape.strokeColor = stroke?.cgColor
            shape.lineWidth = width * unit
            layer.addSublayer(shape)
        }

        switch mark.shape {
        case .words, .lines:
            let area = CGMutablePath()
            let underline = CGMutablePath()
            for box in mark.boxes {
                area.addRoundedRect(in: box.insetBy(dx: -1, dy: -0.8), cornerWidth: 1.5, cornerHeight: 1.5)
                underline.move(to: CGPoint(x: box.minX - 0.5, y: box.minY - 0.9))
                underline.addLine(to: CGPoint(x: box.maxX + 0.5, y: box.minY - 0.9))
            }
            add(area, fill: ink.withAlphaComponent(item.isSelected ? 0.30 : 0.16))
            if mark.shape == .words {
                add(underline, stroke: ink, width: 0.9)
            } else {
                add(CGPath(rect: CGRect(x: tag.midX - 0.8, y: mark.bounds.minY, width: 1.6, height: mark.bounds.height), transform: nil), fill: ink)
            }
        case .area:
            let frame = CGPath(roundedRect: mark.bounds, cornerWidth: 5, cornerHeight: 5, transform: nil)
            add(frame, fill: ink.withAlphaComponent(item.isSelected ? 0.14 : 0.05), stroke: ink, width: 1.3)
        }

        add(CGPath(ellipseIn: tag, transform: nil), fill: ink)
        if let symbol = Self.symbols[mark.kind] {
            let picture = CALayer()
            picture.contents = symbol
            picture.contentsGravity = .resizeAspect
            picture.minificationFilter = .trilinear
            picture.bounds.size = CGSize(width: 5.6 * unit, height: 5.6 * unit)
            picture.position = CGPoint(x: tag.midX, y: tag.midY).applying(place)
            layer.addSublayer(picture)
        }
    }

    /// The round tag beside the column: left of the first one, right of the second.
    private func tag(of item: Item) -> CGRect {
        let mark = item.mark
        let size: CGFloat = 9
        let x = mark.place.column == 0 ? item.textEdges.lowerBound - size - 5 : item.textEdges.upperBound + 5
        let y = mark.shape == .area ? mark.bounds.maxY - size : (mark.boxes.first ?? mark.bounds).midY - size / 2
        return CGRect(x: x, y: y, width: size, height: size)
    }

    private static let symbols: [Mark.Kind: CGImage] = Dictionary(uniqueKeysWithValues: Mark.Kind.allCases.compactMap { kind in
        let configuration = UIImage.SymbolConfiguration(pointSize: 40, weight: .bold)
        guard let symbol = UIImage(systemName: kind.symbol, withConfiguration: configuration)?
            .withTintColor(.white, renderingMode: .alwaysOriginal) else { return nil }
        let image = UIGraphicsImageRenderer(size: symbol.size).image { _ in symbol.draw(at: .zero) }
        return image.cgImage.map { (kind, $0) }
    })
}
