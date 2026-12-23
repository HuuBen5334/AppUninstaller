import SwiftUI

enum Space {
    static let xs: CGFloat = 4
    static let s: CGFloat = 8
    static let m: CGFloat = 12
    static let l: CGFloat = 16
}

enum Size {
    static let listIcon: CGFloat = 20
    static let headerIcon: CGFloat = 48
    static let sidebar: (min: CGFloat, ideal: CGFloat, max: CGFloat) = (180, 220, 320)
    static let window = CGSize(width: 900, height: 600)
    static let minimumWindow = CGSize(width: 560, height: 360)
    /// Below this width the location column and the side-by-side header no longer fit.
    static let compactWidth: CGFloat = 480
    static let sizeColumn: CGFloat = 72
}

enum Motion {
    static func reveal(reduced: Bool) -> Animation? {
        reduced ? nil : .easeOut(duration: 0.15)
    }
}

enum Ink {
    static let primary = Color.primary
    static let muted = Color.secondary
    static let accent = Color.accentColor
    /// Lets a button color its own label, which changes when the window is inactive.
    static let fromControl: Color? = nil
    static let failure = Color(nsColor: .systemRed)
}

extension Double {
    static let dimmed = 0.5
}

enum TextRole: CaseIterable {
    case focal, figure, heading, body, meta

    var size: CGFloat {
        switch self {
        case .focal: 22
        case .figure: 15
        case .heading, .body: 13
        case .meta: 11
        }
    }

    var weight: Font.Weight {
        switch self {
        case .focal: .bold
        case .figure: .medium
        case .heading: .semibold
        case .body, .meta: .regular
        }
    }
}

private struct TextScaleKey: EnvironmentKey {
    static let defaultValue: CGFloat = 1
}

extension EnvironmentValues {
    /// Multiplies every text size. The layout tests use it to check doubled text.
    var textScale: CGFloat {
        get { self[TextScaleKey.self] }
        set { self[TextScaleKey.self] = newValue }
    }
}

private struct TextRoleModifier: ViewModifier {
    @Environment(\.textScale) private var scale
    let role: TextRole
    let ink: Color?

    func body(content: Content) -> some View {
        let sized = content.font(.system(size: role.size * scale, weight: role.weight))
        if let ink { sized.foregroundStyle(ink) } else { sized }
    }
}

extension View {
    func text(_ role: TextRole, _ ink: Color? = Ink.primary) -> some View {
        modifier(TextRoleModifier(role: role, ink: ink))
    }
}
