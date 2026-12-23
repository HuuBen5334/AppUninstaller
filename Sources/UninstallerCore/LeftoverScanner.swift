import Foundation

public enum MatchReason: Hashable, Sendable {
    case application
    case identifier
    case appGroup
    case launchesApp
    case name

    public var explanation: String {
        switch self {
        case .application: "The app itself"
        case .identifier: "Matches the app's ID"
        case .appGroup: "Belongs to the app's group"
        case .launchesApp: "Starts a program inside the app"
        case .name: "Only the name matches"
        }
    }
}

public struct FoundItem: Identifiable, Hashable, Sendable {
    public let item: RemovableItem
    public let category: Category
    public let reason: MatchReason
    public let sharedWith: [String]
    public let size: Int64

    public var id: String { item.url.path }
    public var url: URL { item.url }
    /// Certain matches start ticked. Name-only and shared files wait for the person to decide.
    public var isPreselected: Bool { reason != .name && sharedWith.isEmpty }
}

public struct ScanResult: Sendable {
    public let app: InstalledApp
    public let application: FoundItem
    public let leftovers: [FoundItem]
    /// Folders that exist but could not be read, so their contents are unknown.
    public let unreadable: [URL]
}

public struct LeftoverScanner: Sendable {
    let layout: FileSystemLayout
    let policy: RemovalPolicy
    let finder: AppFinder

    public init(layout: FileSystemLayout, signature: @escaping @Sendable (URL) -> CodeSignature = CodeSignature.read) {
        self.layout = layout
        self.finder = AppFinder(layout: layout, signature: signature)
        self.policy = RemovalPolicy(layout: layout)
    }

    public func scan(_ app: InstalledApp, installed: [InstalledApp]) -> ScanResult? {
        guard let bundle = policy.application(app) else { return nil }
        let others = installed.filter { $0.id != app.id } + finder.unlistedApps(besides: installed + [app])
        var found: [String: FoundItem] = [:]
        var unreadable: [URL] = []

        for location in layout.locations where fileKind(location.url) == .directory {
            guard let names = try? FileManager.default.contentsOfDirectory(atPath: location.url.path) else {
                unreadable.append(location.url)
                continue
            }
            for url in names.map(location.url.appendingPathComponent) {
                for (candidate, reason) in matches(url, in: location, app: app, others: others) {
                    guard found[candidate.path] == nil, let item = policy.leftover(candidate, of: app) else { continue }
                    let mine = reason == .identifier ? identifierLength(candidate, app: app) ?? 0 : 0
                    let sharers = others.filter { other in
                        switch claims(candidate, in: location, app: other) {
                        case nil: false
                        case .identifier: identifierLength(candidate, app: other) ?? 0 >= mine
                        default: true
                        }
                    }
                    found[candidate.path] = FoundItem(
                        item: item, category: location.category, reason: reason,
                        sharedWith: sharers.map(\.name), size: diskUsage(candidate)
                    )
                }
            }
        }

        return ScanResult(
            app: app,
            application: FoundItem(item: bundle, category: .application, reason: .application, sharedWith: [], size: diskUsage(app.url)),
            leftovers: found.values.sorted { $0.url.path < $1.url.path },
            unreadable: unreadable
        )
    }

    private func matches(_ url: URL, in location: SearchLocation, app: InstalledApp, others: [InstalledApp]) -> [(URL, MatchReason)] {
        if let reason = claims(url, in: location, app: app) {
            guard reason == .identifier else { return [(url, reason)] }
            let mine = identifierLength(url, app: app) ?? 0
            let closest = others.compactMap { identifierLength(url, app: $0) }.max() ?? 0
            return closest > mine ? [] : [(url, reason)]
        }
        guard location.matching.contains(.vendorFolder), let vendor = app.vendorKey,
              normalizedName(url.lastPathComponent) == vendor, fileKind(url) == .directory
        else { return [] }
        return directoryEntries(url).filter { claimsInVendorFolder($0, app: app) }.map { ($0, .name) }
    }

    private func claims(_ url: URL, in location: SearchLocation, app: InstalledApp) -> MatchReason? {
        let name = url.lastPathComponent
        let isDirectChild = url.deletingLastPathComponent().path == location.url.path
        guard isDirectChild else { return claimsInVendorFolder(url, app: app) ? .name : nil }

        let rules = location.matching
        if rules.contains(.launchItem) {
            if launchedProgram(url).map({ $0.hasPrefix(app.url.path + "/") && !$0.contains("/../") }) == true { return .launchesApp }
            return identifierLength(url, app: app) == nil ? nil : .identifier
        }
        if rules.contains(.identifier) {
            if app.appGroups.contains(name) { return .appGroup }
            if identifierLength(url, app: app) != nil { return .identifier }
        }
        if rules.contains(.name), app.nameKeys.contains(nameKey(name)) { return .name }
        if rules.contains(.hiddenName), name.hasPrefix("."), app.nameKeys.contains(normalizedName(name)) { return .name }
        if rules.contains(.crashReport), isCrashReport(name, of: app) { return .name }
        return nil
    }

    private func claimsInVendorFolder(_ url: URL, app: InstalledApp) -> Bool {
        guard let vendor = app.vendorKey, normalizedName(url.deletingLastPathComponent().lastPathComponent) == vendor else { return false }
        let key = nameKey(url.lastPathComponent)
        return app.nameKeys.contains(key) || (key.count >= 3 && app.nameKeys.contains(vendor + key))
    }

    private func identifierLength(_ url: URL, app: InstalledApp) -> Int? {
        var name = IdentifierMatch.withoutGroupPrefix(url.lastPathComponent)
        if UUID(uuidString: name) != nil {
            let metadata = readPropertyList(url.appendingPathComponent(".com.apple.containermanagerd.metadata.plist"))
            guard let id = metadata?["MCMMetadataIdentifier"] as? String else { return nil }
            name = id
        }
        let ids = [app.bundleID].compactMap { $0 } + app.helperIDs
        return ids.compactMap { IdentifierMatch.length(of: $0, in: name) }.max()
    }

    private func nameKey(_ fileName: String) -> String {
        let removable = ["plist", "log", "savedstate", "plugin", "prefpane", "qlgenerator", "workflow", "service"]
        let url = URL(fileURLWithPath: "/" + fileName)
        let base = removable.contains(url.pathExtension.lowercased()) ? url.deletingPathExtension().lastPathComponent : fileName
        return normalizedName(base)
    }

    private func launchedProgram(_ url: URL) -> String? {
        guard url.pathExtension == "plist", let job = readPropertyList(url) else { return nil }
        return job["Program"] as? String ?? (job["ProgramArguments"] as? [String])?.first
    }

    /// Reports are named after the process, then a separator and a date or machine ID.
    private func isCrashReport(_ fileName: String, of app: InstalledApp) -> Bool {
        guard let process = app.executableName, process.count >= 3, fileName.hasPrefix(process) else { return false }
        let rest = fileName.dropFirst(process.count)
        guard let separator = rest.first, separator == "-" || separator == "_" else { return false }
        return rest.dropFirst().first?.isHexDigit ?? false
    }
}
