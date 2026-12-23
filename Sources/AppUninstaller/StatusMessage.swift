import SwiftUI

/// A plain line of state, with a spinner while work is going on.
struct StatusMessage: View {
    let text: String
    var isBusy = false

    var body: some View {
        HStack(spacing: Space.s) {
            if isBusy {
                ProgressView().controlSize(.small)
            }
            Text(text)
                .text(.body, Ink.muted)
                .multilineTextAlignment(.center)
        }
        .padding(Space.l)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
