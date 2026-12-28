import SwiftUI

/// Five pens standing in a tray. The one in hand stands taller.
struct PenTray: View {
    var model: ReaderModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 0) {
            ForEach(Array(Mark.Kind.allCases.enumerated()), id: \.element) { index, kind in
                let isPicked = model.pen == kind || (model.hasSeenPencil && model.activePen == kind)
                Button { model.pick(kind) } label: {
                    VStack(spacing: 5) {
                        PenDrawing(kind: kind)
                            .frame(width: 30, height: 74)
                            .offset(y: isPicked ? 4 : 30)
                            .frame(height: 58, alignment: .top)
                            .clipped()
                        Text(kind.name)
                            .font(.caption.weight(isPicked ? .bold : .medium))
                            .foregroundStyle(isPicked ? kind.color : .secondary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }
                    .frame(width: 66)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .keyboardShortcut(KeyEquivalent(Character("\(index + 1)")), modifiers: .command)
                .accessibilityLabel("\(kind.name) pen")
                .accessibilityAddTraits(isPicked ? .isSelected : [])
            }
        }
        .animation(reduceMotion ? nil : .spring(duration: 0.28, bounce: 0.35), value: model.activePen)
        .animation(reduceMotion ? nil : .spring(duration: 0.28, bounce: 0.35), value: model.pen)
        .padding(.horizontal, 10)
        .padding(.top, 8)
        .padding(.bottom, 10)
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .glassEffect(.regular.tint(Color(.systemBackground).opacity(0.75)), in: .rect(cornerRadius: 26))
        // Ink between two pens should not end up on the page below.
        .contentShape(.rect(cornerRadius: 26))
        .gesture(DragGesture(minimumDistance: 0))
        .sensoryFeedback(.selection, trigger: model.pen)
    }
}

/// Each kind is a different pen, so the tray reads without its labels too.
struct PenDrawing: View {
    var kind: Mark.Kind

    var body: some View {
        Canvas { context, size in
            let ink = Color(uiColor: kind.ink)
            let middle = size.width / 2
            func barrel(top: CGFloat, width: CGFloat, color: Color, corner: CGFloat = 3) {
                let rect = CGRect(x: middle - width / 2, y: top, width: width, height: size.height + 10 - top)
                let path = Path(roundedRect: rect, cornerRadius: corner)
                context.fill(path, with: .color(color))
                context.fill(path, with: .linearGradient(
                    Gradient(stops: [
                        .init(color: .black.opacity(0.18), location: 0),
                        .init(color: .white.opacity(0.35), location: 0.3),
                        .init(color: .white.opacity(0), location: 0.55),
                        .init(color: .black.opacity(0.30), location: 1),
                    ]),
                    startPoint: CGPoint(x: rect.minX, y: 0), endPoint: CGPoint(x: rect.maxX, y: 0)
                ))
            }
            func shape(_ points: [(CGFloat, CGFloat)], _ color: Color) {
                var path = Path()
                path.addLines(points.map { CGPoint(x: middle + $0.0, y: $0.1) })
                path.closeSubpath()
                context.fill(path, with: .color(color))
            }
            let metal = Color(white: 0.82)

            switch kind {
            case .major: // Fountain pen
                var nib = Path()
                nib.move(to: CGPoint(x: middle, y: 1))
                nib.addQuadCurve(to: CGPoint(x: middle + 7, y: 21), control: CGPoint(x: middle + 5, y: 10))
                nib.addLine(to: CGPoint(x: middle - 7, y: 21))
                nib.addQuadCurve(to: CGPoint(x: middle, y: 1), control: CGPoint(x: middle - 5, y: 10))
                context.fill(nib, with: .color(Color(red: 0.90, green: 0.76, blue: 0.45)))
                context.fill(Path(ellipseIn: CGRect(x: middle - 1.4, y: 13, width: 2.8, height: 2.8)), with: .color(.black.opacity(0.65)))
                context.stroke(Path { $0.move(to: CGPoint(x: middle, y: 2)); $0.addLine(to: CGPoint(x: middle, y: 13)) },
                               with: .color(.black.opacity(0.55)), lineWidth: 0.8)
                barrel(top: 20, width: 15, color: Color(white: 0.16))
                barrel(top: 34, width: 20, color: ink)
                context.fill(Path(CGRect(x: middle - 10, y: 34, width: 20, height: 2.5)), with: .color(Color(red: 0.90, green: 0.76, blue: 0.45)))
            case .minor: // Ballpoint
                shape([(-1, 2), (1, 2), (1.6, 8), (-1.6, 8)], metal)
                shape([(-1.8, 8), (1.8, 8), (7, 26), (-7, 26)], Color(white: 0.70))
                barrel(top: 25, width: 14, color: Color(white: 0.94))
                barrel(top: 46, width: 14, color: ink, corner: 1)
            case .typo: // Pencil
                shape([(-1.6, 5), (0, 1), (1.6, 5), (3, 9), (-3, 9)], ink)
                shape([(-3, 9), (3, 9), (9, 26), (-9, 26)], Color(red: 0.93, green: 0.78, blue: 0.58))
                barrel(top: 25, width: 18, color: ink, corner: 1)
                context.fill(Path(CGRect(x: middle - 3.2, y: 25, width: 0.8, height: 60)), with: .color(.black.opacity(0.22)))
                context.fill(Path(CGRect(x: middle + 3.4, y: 25, width: 0.8, height: 60)), with: .color(.black.opacity(0.22)))
            case .question: // Felt tip
                let tip = Path(roundedRect: CGRect(x: middle - 2.2, y: 2, width: 4.4, height: 12), cornerRadius: 2.2)
                context.fill(tip, with: .color(ink))
                shape([(-4, 12), (4, 12), (8, 27), (-8, 27)], Color(white: 0.92))
                barrel(top: 26, width: 18, color: ink)
            case .strength: // Highlighter
                shape([(-6, 8), (6, 2), (6, 17), (-6, 17)], ink)
                shape([(-8, 16), (8, 16), (11, 28), (-11, 28)], Color(white: 0.20))
                barrel(top: 27, width: 24, color: ink, corner: 4)
            }
        }
        .accessibilityHidden(true)
    }
}
