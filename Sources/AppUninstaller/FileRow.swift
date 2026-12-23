import SwiftUI
import UninstallerCore

struct FileRowContent {
    let url: URL
    let size: Int64
    /// Always on screen, for something to know before ticking.
    var note: String?
    /// Behind the caret, above the full path.
    let details: String
    var showsFolderWhenCompact = false
}

/// One line of the file table. The caret opens the reason and the full path.
struct FileRow<Leading: View>: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.textScale) private var textScale
    @State private var isOpen = false

    let file: FileRowContent
    let isCompact: Bool
    var failure: String?
    var canShowInFinder = true
    @ViewBuilder let leading: Leading

    var body: some View {
        VStack(alignment: .leading, spacing: Space.xs) {
            HStack(spacing: Space.s) {
                leading
                Text(file.url.lastPathComponent)
                    .text(.body)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if !isCompact {
                    Text(file.url.abbreviatedParent)
                        .text(.meta, Ink.muted)
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                Text(file.size.fileSize)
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
                .accessibilityValue(file.url.lastPathComponent)
            }
            if isCompact, file.showsFolderWhenCompact {
                Text(file.url.abbreviatedParent)
                    .text(.meta, Ink.muted)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            if let note = file.note {
                Text(note).text(.meta)
            }
            if let failure {
                Text(failure)
                    .text(.meta, Ink.failure)
                    .textSelection(.enabled)
            }
            if isOpen {
                VStack(alignment: .leading, spacing: Space.xs) {
                    Text(file.details)
                    Text(file.url.path).textSelection(.enabled)
                }
                .text(.meta, Ink.muted)
            }
        }
        .help(file.url.path)
        .contextMenu {
            if canShowInFinder {
                Button("Show in Finder") { Finder.show(file.url) }
            }
        }
    }
}
