import SwiftUI
import UninstallerCore

/// One line of the file table. The caret opens the reason and the full path.
struct FileRow<Leading: View>: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.textScale) private var textScale
    @State private var isOpen = false

    let item: FoundItem
    let isCompact: Bool
    var failure: String?
    var canShowInFinder = true
    @ViewBuilder let leading: Leading

    var body: some View {
        VStack(alignment: .leading, spacing: Space.xs) {
            HStack(spacing: Space.s) {
                leading
                Text(item.url.lastPathComponent)
                    .text(.body)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if !isCompact {
                    Text(item.url.abbreviatedParent)
                        .text(.meta, Ink.muted)
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                Text(item.size.fileSize)
                    .text(.meta, Ink.muted)
                    .monospacedDigit()
                    .lineLimit(1)
                    .frame(width: Size.sizeColumn * textScale, alignment: .trailing)
                Button {
                    withAnimation(Motion.reveal(reduced: reduceMotion)) { isOpen.toggle() }
                } label: {
                    Caret(isOpen: isOpen)
                }
                .buttonStyle(.borderless)
                .accessibilityLabel(isOpen ? "Hide details" : "Show details")
                .accessibilityValue(item.url.lastPathComponent)
            }
            if isCompact, !item.isPreselected, item.reason != .application {
                Text(item.url.abbreviatedParent)
                    .text(.meta, Ink.muted)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            if let sharing {
                Text(sharing).text(.meta)
            }
            if let failure {
                Text(failure)
                    .text(.meta, Ink.failure)
                    .textSelection(.enabled)
            }
            if isOpen {
                VStack(alignment: .leading, spacing: Space.xs) {
                    Text("\(item.category.rawValue). \(item.reason.explanation).")
                    Text(item.url.path).textSelection(.enabled)
                }
                .text(.meta, Ink.muted)
            }
        }
        .help(item.url.path)
        .contextMenu {
            if canShowInFinder {
                Button("Show in Finder") { Finder.show(item.url) }
            }
        }
    }

    private var sharing: String? { item.sharing }
}
