import SwiftUI
import UIKit

/// The five inks are the only strong colors in the app. The desk behind the papers is blotter green.
extension Mark.Kind {
    /// On paper, which stays white in the dark too.
    var ink: UIColor {
        switch self {
        case .major: UIColor(red: 0.78, green: 0.07, blue: 0.16, alpha: 1)
        case .minor: UIColor(red: 0.08, green: 0.36, blue: 0.75, alpha: 1)
        case .typo: UIColor(red: 0.85, green: 0.42, blue: 0.00, alpha: 1)
        case .question: UIColor(red: 0.47, green: 0.21, blue: 0.75, alpha: 1)
        case .strength: UIColor(red: 0.05, green: 0.50, blue: 0.30, alpha: 1)
        }
    }

    private var brightInk: UIColor {
        switch self {
        case .major: UIColor(red: 1.00, green: 0.42, blue: 0.45, alpha: 1)
        case .minor: UIColor(red: 0.45, green: 0.70, blue: 1.00, alpha: 1)
        case .typo: UIColor(red: 1.00, green: 0.68, blue: 0.28, alpha: 1)
        case .question: UIColor(red: 0.76, green: 0.60, blue: 1.00, alpha: 1)
        case .strength: UIColor(red: 0.40, green: 0.84, blue: 0.60, alpha: 1)
        }
    }

    /// In the interface, light or dark.
    var color: Color {
        Color(UIColor { $0.userInterfaceStyle == .dark ? brightInk : ink })
    }
}

enum Desk {
    static let color = Color(.desk)
    static let uiColor = UIColor(resource: .desk)

    /// For bars that switch to light text, which would otherwise pick the night color by day.
    static func color(in scheme: ColorScheme) -> Color {
        Color(uiColor: uiColor.resolvedColor(with: UITraitCollection(userInterfaceStyle: scheme == .dark ? .dark : .light)))
    }
}

extension Color {
    /// Text that does something when tapped.
    static let action = Color(uiColor: UIColor {
        $0.userInterfaceStyle == .dark
            ? UIColor(red: 0.55, green: 0.86, blue: 0.71, alpha: 1)
            : UIColor(red: 0.08, green: 0.38, blue: 0.28, alpha: 1)
    })
}

/// The one filled button on a screen.
struct InkButtonStyle: ButtonStyle {
    var fill = Color(.label)
    var label: Color = Color(.systemBackground)
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.body.weight(.semibold))
            .foregroundStyle(label)
            .padding(.horizontal, 22)
            .frame(minHeight: 50)
            .background(fill, in: .capsule)
            .opacity(isEnabled ? (configuration.isPressed ? 0.75 : 1) : 0.35)
            .contentShape(.capsule)
    }
}

/// The small round tag that names a kind without relying on color.
struct KindTag: View {
    var kind: Mark.Kind
    var size: CGFloat = 20

    var body: some View {
        Image(systemName: kind.symbol)
            .font(.system(size: size * 0.52, weight: .bold))
            .foregroundStyle(Color(.systemBackground))
            .frame(width: size, height: size)
            .background(kind.color, in: .circle)
            .accessibilityHidden(true)
    }
}
