import CoreGraphics
import Foundation

/// What a pen stroke picked out on the page.
struct Caught: Sendable {
    var shape: Mark.Shape
    var boxes: [CGRect]
    var quote: String
    var column: Int
    var lines: ClosedRange<Int>?
}

extension PageLayout {
    /// Turns a stroke into the words, lines or area it means.
    ///
    /// - On a word, without moving: that word.
    /// - Along the text (under, over or through it): those words.
    /// - Down the margin: those lines.
    /// - Around something: a word if it is small, otherwise the whole area.
    ///
    /// A pencil underlines, so its ink belongs to the line above it. A finger goes over the words themselves.
    func read(_ stroke: [CGPoint], underlines: Bool = true) -> Caught? {
        guard let first = stroke.first, let last = stroke.last else { return nil }
        let box = Self.bounds(of: stroke)
        let length = zip(stroke, stroke.dropFirst()).reduce(0) { $0 + hypot($1.1.x - $1.0.x, $1.1.y - $1.0.y) }

        if length < 5 { return word(at: first) }

        let gap = hypot(last.x - first.x, last.y - first.y)
        let isLoop = gap < 0.25 * length
            && Self.area(of: stroke) > 0.35 * box.width * box.height
            && min(box.width, box.height) > 0.6 * pitch
        if isLoop { return loop(stroke, box: box) }

        if box.height > 1.5 * pitch, box.width < 0.45 * box.height { return margin(box) }

        return along(first: first, last: last, box: box, stroke: stroke, lean: underlines ? 0.18 * pitch : 0)
    }

    /// The words inside a text selection.
    func words(in rects: [CGRect]) -> Caught? {
        let picked = lines.enumerated().compactMap { index, line -> (Int, [Word])? in
            let words = line.words.filter { word in
                rects.contains { $0.insetBy(dx: -0.5, dy: -1).contains(CGPoint(x: word.box.midX, y: word.box.midY)) }
            }
            return words.isEmpty ? nil : (index, words)
        }
        return caught(.words, picked)
    }

    /// The running text between two spots, in either direction, like a text selection.
    func words(from one: CGPoint, to other: CGPoint, lean: CGFloat = 0) -> Caught? {
        guard var start = nearestLine(to: one, lean: lean), var end = nearestLine(to: other, lean: lean) else { return nil }
        var (startX, endX) = (one.x, other.x)
        if start.index > end.index || (start.index == end.index && startX > endX) {
            swap(&start, &end)
            swap(&startX, &endX)
        }
        let picked = (start.index...end.index).compactMap { index -> (Int, [Word])? in
            let words = lines[index].words.filter {
                (index != start.index || $0.box.maxX > startX) && (index != end.index || $0.box.minX < endX)
            }
            return words.isEmpty ? nil : (index, words)
        }
        return caught(.words, picked)
    }

    /// True beside and between the columns, where a stroke downward means whole lines.
    func isMargin(_ point: CGPoint) -> Bool {
        (hasTwoColumns ? [0, 1] : [0]).allSatisfy { column in
            let edges = edges(ofColumn: column)
            return point.x < edges.lowerBound + 4 || point.x > edges.upperBound - 4
        }
    }

    // MARK: The kinds of stroke

    private func nearestLine(to point: CGPoint, lean: CGFloat) -> (index: Int, distance: CGFloat)? {
        lines.enumerated().map { index, line in
            let across = max(line.box.minX - point.x, point.x - line.box.maxX, 0)
            return (index, 2 * abs(line.box.midY - point.y - lean) + across)
        }
        .min { $0.1 < $1.1 }
    }

    private func word(at point: CGPoint) -> Caught? {
        let nearest = lines.enumerated()
            .flatMap { index, line in line.words.map { (index, $0, Self.distance(from: point, to: $0.box)) } }
            .min { $0.2 < $1.2 }
        guard let nearest, nearest.2 < 8 else { return nil }
        return caught(.words, [(nearest.0, [nearest.1])])
    }

    private func loop(_ stroke: [CGPoint], box: CGRect) -> Caught? {
        let picked = lines.enumerated().compactMap { index, line -> (Int, [Word])? in
            let words = line.words.filter { Self.isInside(CGPoint(x: $0.box.midX, y: $0.box.midY), stroke) }
            return words.isEmpty ? nil : (index, words)
        }
        if picked.count == 1, box.height < 3 * pitch { return caught(.words, picked) }
        // A ring around running text means the passage, not the pieces of lines inside the ring.
        if let first = picked.first, let last = picked.last,
           picked.count(where: { isWide(lines[$0.0]) }) * 2 > picked.count,
           let start = first.1.first, let end = last.1.last {
            return words(
                from: CGPoint(x: start.box.minX + 0.5, y: start.box.midY),
                to: CGPoint(x: end.box.maxX - 0.5, y: end.box.midY)
            )
        }
        var result = caught(.area, picked) ?? Caught(shape: .area, boxes: [], quote: "", column: Self.column(of: box, gutter: gutter))
        result.boxes = [box]
        if let top = lineNumber(at: box.maxY - pitch / 2, column: result.column),
           let bottom = lineNumber(at: box.minY + pitch / 2, column: result.column) {
            result.lines = min(top, bottom)...max(top, bottom)
        }
        return result
    }

    private func margin(_ box: CGRect) -> Caught? {
        let columns = hasTwoColumns ? [0, 1] : [0]
        let column = columns.min {
            Self.distance(from: box.midX, to: edges(ofColumn: $0)) < Self.distance(from: box.midX, to: edges(ofColumn: $1))
        } ?? 0
        let reach = (box.minY - 0.15 * pitch)...(box.maxY + 0.15 * pitch)
        let picked = lines.enumerated()
            .filter { $0.element.column == column && reach.contains($0.element.box.midY) }
            .map { ($0.offset, $0.element.words) }
        return caught(.lines, picked)
    }

    private func along(first: CGPoint, last: CGPoint, box: CGRect, stroke: [CGPoint], lean: CGFloat) -> Caught? {
        if box.height < 1.3 * pitch {
            let middle = CGPoint(x: box.midX, y: stroke.map(\.y).reduce(0, +) / CGFloat(stroke.count))
            guard let line = nearestLine(to: middle, lean: lean), line.distance < 3 * pitch else { return nil }
            // Words on this height, even if a wide gap splits them, as in a table row.
            let row = lines.enumerated().filter {
                $0.element.column == lines[line.index].column
                    && abs($0.element.box.midY - lines[line.index].box.midY) < 0.4 * pitch
            }
            let picked = row.compactMap { index, line -> (Int, [Word])? in
                let words = line.words.filter { word in
                    let shared = min(box.maxX, word.box.maxX) - max(box.minX, word.box.minX)
                    return shared > 0.35 * word.box.width || shared > 0.7 * box.width
                }
                return words.isEmpty ? nil : (index, words)
            }
            return picked.isEmpty ? word(at: CGPoint(x: middle.x, y: lines[line.index].box.midY)) : caught(.words, picked)
        }

        guard let start = nearestLine(to: first, lean: lean), let end = nearestLine(to: last, lean: lean),
              start.distance < 3 * pitch, end.distance < 3 * pitch else {
            return box.width > pitch && box.height > pitch ? loop(Self.corners(of: box), box: box) : nil
        }
        return words(from: first, to: last, lean: lean)
    }

    private func caught(_ shape: Mark.Shape, _ picked: [(Int, [Word])]) -> Caught? {
        guard let first = picked.first, let last = picked.last else { return nil }
        let column = lines[first.0].column
        let numbers = [first, last].compactMap { lineNumber(at: lines[$0.0].box.midY, column: lines[$0.0].column) }
        return Caught(
            shape: shape,
            boxes: picked.map { $0.1.map(\.box).reduce(CGRect.null) { $0.union($1) } },
            quote: Self.quote(picked.map { $0.1.map(\.text) }),
            column: column,
            lines: numbers.count == 2 ? min(numbers[0], numbers[1])...max(numbers[0], numbers[1]) : nil
        )
    }

    // MARK: Text

    /// Joins lines back into running text and undoes the hyphens at line ends.
    static func quote(_ lines: [[String]]) -> String {
        var text = ""
        for line in lines {
            let next = line.joined(separator: " ")
            if text.isEmpty {
                text = next
            } else if text.hasSuffix("-"), let start = next.first, start.isLowercase {
                let stem = text.dropLast().split(separator: " ").last.map { $0.lowercased() } ?? ""
                if !keepsHyphen.contains(where: { stem == $0 || stem.hasSuffix("-" + $0) }) { text.removeLast() }
                text += next
            } else {
                text += " " + next
            }
        }
        return text.precomposedStringWithCompatibilityMapping
    }

    /// Prefixes that keep their hyphen when a line breaks after them.
    private static let keepsHyphen = [
        "zero", "non", "cross", "self", "state", "multi", "well", "long", "short", "high", "low", "real", "on", "off",
        "peer", "end", "two", "three", "one", "open", "time", "large", "small", "constant", "trust",
    ]

    // MARK: Geometry

    static func bounds(of points: [CGPoint]) -> CGRect {
        let xs = points.map(\.x), ys = points.map(\.y)
        guard let left = xs.min(), let right = xs.max(), let bottom = ys.min(), let top = ys.max() else { return .null }
        return CGRect(x: left, y: bottom, width: right - left, height: top - bottom)
    }

    private static func area(of points: [CGPoint]) -> CGFloat {
        guard let first = points.first else { return 0 }
        let sum = zip(points, points.dropFirst() + [first]).reduce(0) { $0 + $1.0.x * $1.1.y - $1.1.x * $1.0.y }
        return abs(sum) / 2
    }

    private static func isInside(_ point: CGPoint, _ polygon: [CGPoint]) -> Bool {
        guard var previous = polygon.last else { return false }
        var inside = false
        for corner in polygon {
            if (corner.y > point.y) != (previous.y > point.y),
               point.x < (previous.x - corner.x) * (point.y - corner.y) / (previous.y - corner.y) + corner.x {
                inside.toggle()
            }
            previous = corner
        }
        return inside
    }

    private static func corners(of box: CGRect) -> [CGPoint] {
        [CGPoint(x: box.minX, y: box.minY), CGPoint(x: box.maxX, y: box.minY),
         CGPoint(x: box.maxX, y: box.maxY), CGPoint(x: box.minX, y: box.maxY)]
    }

    private static func distance(from point: CGPoint, to box: CGRect) -> CGFloat {
        hypot(max(box.minX - point.x, point.x - box.maxX, 0), max(box.minY - point.y, point.y - box.maxY, 0))
    }

    private static func distance(from x: CGFloat, to range: ClosedRange<CGFloat>) -> CGFloat {
        max(range.lowerBound - x, x - range.upperBound, 0)
    }
}
