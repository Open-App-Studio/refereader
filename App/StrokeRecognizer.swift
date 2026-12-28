import UIKit

/// Follows one pen stroke. Apple Pencil always draws; a finger only when it holds a pen,
/// and then only along the text. A finger that moves up or down scrolls, as everywhere else.
final class StrokeRecognizer: UIGestureRecognizer {
    var fingerDraws = false
    /// Whether a downward stroke may start here, which is so in the margin.
    var isMargin: ((CGPoint) -> Bool)?
    private(set) var points: [CGPoint] = []
    private(set) var isPencil = false
    private var touch: UITouch?

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        guard touch == nil, touches.count == 1, let first = touches.first, event.allTouches?.count == 1 else {
            // A second finger means scrolling or zooming.
            if state == .possible { state = .failed }
            return
        }
        isPencil = first.type == .pencil
        guard isPencil || fingerDraws else {
            state = .failed
            return
        }
        touch = first
        points = [first.location(in: view)]
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) {
        guard let touch, touches.contains(touch), let start = points.first else { return }
        points += (event.coalescedTouches(for: touch) ?? [touch]).map { $0.location(in: view) }
        if state == .possible {
            let now = touch.location(in: view)
            let (across, down) = (abs(now.x - start.x), abs(now.y - start.y))
            // Below this it is still a tap.
            guard hypot(across, down) > (isPencil ? 4 : 8) else { return }
            let scrolls = !isPencil && down > 1.2 * across && isMargin?(start) != true
            state = scrolls ? .failed : .began
        } else {
            state = .changed
        }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) {
        guard let touch, touches.contains(touch) else { return }
        state = state == .possible ? .failed : .ended
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) {
        state = state == .possible ? .failed : .cancelled
    }

    override func reset() {
        touch = nil
        points = []
    }

    override func canBePrevented(by other: UIGestureRecognizer) -> Bool { !isPencil }
}
