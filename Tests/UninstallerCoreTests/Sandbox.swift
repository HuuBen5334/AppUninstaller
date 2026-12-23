import Foundation
import Testing
@testable import UninstallerCore

/// A fake disk in a temporary folder.
final class Sandbox {
    let root: URL
    let home: URL
    let layout: FileSystemLayout
    var groups: [String: Set<String>] = [:]

    init() throws {
        root = FileManager.default.temporaryDirectory.resolvingSymlinksInPath()
            .appendingPathComponent("AppUninstallerTests-\(UUID().uuidString)")
        home = root.appendingPathComponent("Users/me")
        layout = FileSystemLayout(root: root, home: home, accountCaches: root.appendingPathComponent("var/C"), accountTemporary: root.appendingPathComponent("var/T"))
        try FileManager.default.createDirectory(at: home, withIntermediateDirectories: true)
    }

    deinit { try? FileManager.default.removeItem(at: root) }

    @discardableResult
    func app(_ name: String, id: String, in folder: String = "Applications", info extra: [String: Any] = [:],
             helpers: [String] = [], groups: Set<String> = []) throws -> URL {
        let url = root.appendingPathComponent("\(folder)/\(name).app")
        let info: [String: Any] = ["CFBundleIdentifier": id, "CFBundleName": name, "CFBundleExecutable": name]
        try plist(url.appendingPathComponent("Contents/Info.plist"), info.merging(extra) { $1 })
        for helper in helpers {
            try plist(url.appendingPathComponent("Contents/Library/LoginItems/\(helper).app/Contents/Info.plist"), ["CFBundleIdentifier": helper])
        }
        self.groups[url.path] = groups
        return url
    }

    func plist(_ url: URL, _ value: [String: Any]) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try PropertyListSerialization.data(fromPropertyList: value, format: .xml, options: 0).write(to: url)
    }

    @discardableResult
    func file(_ path: String) throws -> URL {
        let url = root.appendingPathComponent(path)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("x".utf8).write(to: url)
        return url
    }

    func library(_ path: String) throws { try file("Users/me/Library/" + path) }

    func apps() -> [InstalledApp] {
        AppFinder(layout: layout, signature: signature).installedApps()
    }

    private var signature: @Sendable (URL) -> CodeSignature {
        let groups = groups
        return { CodeSignature(appGroups: groups[$0.resolvingSymlinksInPath().path] ?? []) }
    }

    func scan(_ name: String) throws -> ScanResult {
        let all = apps()
        let app = try #require(all.first { $0.name == name })
        return try #require(LeftoverScanner(layout: layout, signature: signature).scan(app, installed: all))
    }

    func relative(_ items: [FoundItem]) -> Set<String> {
        Set(items.map { String($0.url.path.dropFirst(root.path.count + 1)).replacingOccurrences(of: "Users/me/", with: "~/") })
    }
}
