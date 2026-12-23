import SwiftUI

/// Points along the reading direction when closed and down when open.
struct Caret: View {
    @Environment(\.layoutDirection) private var direction
    let isOpen: Bool

    var body: some View {
        Image(systemName: "chevron.forward")
            .text(.meta, Ink.muted)
            .rotationEffect(isOpen ? .degrees(direction == .leftToRight ? 90 : -90) : .zero)
            .accessibilityHidden(true)
    }
}
