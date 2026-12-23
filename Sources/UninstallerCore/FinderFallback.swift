import Foundation

/// Tries each item directly, then hands the refused ones to Finder in one request, if there is a way to ask it.
func moveToTrash(
    _ items: [RemovableItem], directly: (URL) throws -> Void, throughFinder: (([URL]) -> String?)?
) -> [RemovableItem: RemovalOutcome] {
    var outcomes: [RemovableItem: RemovalOutcome] = [:]
    var refused: [RemovableItem] = []
    for item in items {
        guard !isGone(item.url) else {
            outcomes[item] = .failed("It was already gone.")
            continue
        }
        do {
            try directly(item.url)
            outcomes[item] = .movedToTrash
        } catch {
            // Finder is given aliases, and an alias to a link stands for the link's target.
            if fileKind(item.url) != .link { refused.append(item) }
            outcomes[item] = .failed(error.localizedDescription)
        }
    }
    guard let throughFinder, !refused.isEmpty else { return outcomes }

    let problem = throughFinder(refused.map(\.url))
    for item in refused {
        if isGone(item.url) {
            outcomes[item] = .movedToTrash
        } else if let problem {
            outcomes[item] = .failed(problem)
        }
    }
    return outcomes
}

/// False when the item merely cannot be checked.
private func isGone(_ url: URL) -> Bool {
    var status = stat()
    return lstat(url.path, &status) != 0 && errno == ENOENT
}
