import Foundation
import Testing
@testable import UninstallerCore

@Suite struct AppListTests {
    @Test func listsAppsFromBothFoldersAndSubfolders() throws {
        let disk = try Sandbox()
        try disk.app("Beta", id: "com.x.beta")
        try disk.app("Alpha", id: "com.x.alpha", in: "Users/me/Applications")
        try disk.app("Tool", id: "com.x.tool", in: "Applications/Utilities")
        try disk.file("Applications/notes.txt")
        #expect(disk.apps().map(\.name) == ["Alpha", "Beta", "Tool"])
    }

    @Test func skipsLinksAndBrokenBundles() throws {
        let disk = try Sandbox()
        let real = try disk.app("Real", id: "com.x.real", in: "elsewhere")
        try disk.file("Applications/Broken.app/readme")
        try FileManager.default.createSymbolicLink(at: disk.root.appendingPathComponent("Applications/Link.app"), withDestinationURL: real)
        #expect(disk.apps().isEmpty)
    }
}

@Suite struct ScannerTests {
    @Test func findsTracesByIdentifierEverywhere() throws {
        let disk = try Sandbox()
        try disk.app("Demo", id: "com.acme.Demo")
        let user = [
            "Application Support/com.acme.Demo/db", "Caches/com.acme.Demo/c", "Containers/com.acme.Demo/d",
            "HTTPStorages/com.acme.Demo.binarycookies", "Logs/com.acme.Demo/l", "Preferences/com.acme.Demo.plist",
            "Preferences/ByHost/com.acme.Demo.1234.plist", "Saved Application State/com.acme.demo.savedState/w",
            "WebKit/com.acme.Demo/w", "Group Containers/ABCDE12345.com.acme.Demo/g", "Group Containers/group.com.acme.Demo.shared/g",
        ]
        try user.forEach(disk.library)
        try disk.file("Library/PrivilegedHelperTools/com.acme.Demo.helper")
        try disk.file("var/C/com.acme.Demo/x")

        let result = try disk.scan("Demo")
        #expect(result.leftovers.count == user.count + 2)
        #expect(result.leftovers.allSatisfy { $0.isPreselected })
    }

    @Test func ignoresSimilarIdentifiers() throws {
        let disk = try Sandbox()
        try disk.app("Demo", id: "com.acme.Demo")
        try disk.library("Preferences/com.acme.DemoPro.plist")
        try disk.library("Preferences/com.acme.plist")
        try disk.library("Preferences/org.other.com.acme.Demo.plist")
        #expect(try disk.scan("Demo").leftovers.isEmpty)
    }

    @Test func shortIdentifierDoesNotClaimAWholeVendor() throws {
        let disk = try Sandbox()
        try disk.app("Demo", id: "com.acme")
        try disk.library("Preferences/com.acme.plist")
        try disk.library("Preferences/com.acme.other.plist")
        #expect(disk.relative(try disk.scan("Demo").leftovers) == ["~/Library/Preferences/com.acme.plist"])
    }

    @Test func leavesFilesOfAMoreSpecificInstalledApp() throws {
        let disk = try Sandbox()
        try disk.app("Chrome", id: "com.google.Chrome")
        try disk.app("Canary", id: "com.google.Chrome.canary")
        try disk.library("Preferences/com.google.Chrome.plist")
        try disk.library("Preferences/com.google.Chrome.canary.plist")
        #expect(disk.relative(try disk.scan("Chrome").leftovers) == ["~/Library/Preferences/com.google.Chrome.plist"])
    }

    @Test func sharedGroupIsShownButNotTicked() throws {
        let disk = try Sandbox()
        try disk.app("Word", id: "com.microsoft.Word", groups: ["UBF8T346G9.Office"])
        try disk.app("Excel", id: "com.microsoft.Excel", groups: ["UBF8T346G9.Office"])
        try disk.library("Group Containers/UBF8T346G9.Office/data")
        let item = try #require(try disk.scan("Word").leftovers.first)
        #expect(item.sharedWith == ["Excel"])
        #expect(!item.isPreselected)
    }

    @Test func secondCopyOfTheSameAppProtectsItsFiles() throws {
        let disk = try Sandbox()
        try disk.app("Demo", id: "com.acme.Demo")
        try disk.app("Demo old", id: "com.acme.Demo", in: "Users/me/Applications")
        try disk.library("Preferences/com.acme.Demo.plist")
        #expect(try disk.scan("Demo").leftovers.map(\.isPreselected) == [false])
    }

    @Test func nameMatchesAreNeverTicked() throws {
        let disk = try Sandbox()
        try disk.app("Google Chrome", id: "com.google.Chrome")
        try disk.library("Application Support/Google/Chrome/Default")
        try disk.library("Application Support/Google/Earth/x")
        try disk.library("Google Chrome/x")
        try disk.file("Users/me/.chrome/x")
        try disk.file("Users/me/chrome/mine.txt")
        try disk.library("Logs/DiagnosticReports/Google Chrome-2026-01-02-030405.ips")
        try disk.library("Logs/DiagnosticReports/Google Chrome Helper-2026-01-02-030405.ips")
        let found = try disk.scan("Google Chrome").leftovers
        #expect(disk.relative(found) == [
            "~/Library/Application Support/Google/Chrome", "~/Library/Google Chrome", "~/.chrome",
            "~/Library/Logs/DiagnosticReports/Google Chrome-2026-01-02-030405.ips",
        ])
        #expect(!found.contains { $0.isPreselected })
    }

    @Test func findsLaunchItemsAndVendorHelpersButNotBundledUpdaters() throws {
        let disk = try Sandbox()
        let app = try disk.app("Demo", id: "com.acme.Demo", info: ["SMPrivilegedExecutables": ["com.acme.tool": "x"]],
                               helpers: ["com.acme.login", "org.sparkle-project.Updater"])
        let agents = disk.home.appendingPathComponent("Library/LaunchAgents")
        try disk.plist(agents.appendingPathComponent("odd.plist"), ["ProgramArguments": [app.path + "/Contents/MacOS/bg"]])
        try disk.plist(agents.appendingPathComponent("else.plist"), ["Program": "/usr/bin/true"])
        try disk.file("Library/PrivilegedHelperTools/com.acme.tool")
        try disk.library("Containers/com.acme.login/x")
        try disk.library("Caches/org.sparkle-project.Updater/x")
        let found = try disk.scan("Demo").leftovers
        #expect(disk.relative(found) == [
            "~/Library/LaunchAgents/odd.plist", "Library/PrivilegedHelperTools/com.acme.tool", "~/Library/Containers/com.acme.login",
        ])
        #expect(found.allSatisfy { $0.isPreselected })
    }

    @Test func readsTheOwnerOfAnonymousContainers() throws {
        let disk = try Sandbox()
        try disk.app("Demo", id: "com.acme.Demo")
        let containers = disk.home.appendingPathComponent("Library/Containers")
        let mine = UUID().uuidString
        try disk.plist(containers.appendingPathComponent("\(mine)/.com.apple.containermanagerd.metadata.plist"), ["MCMMetadataIdentifier": "com.acme.Demo"])
        try disk.library("Containers/\(UUID().uuidString)/x")
        #expect(try disk.scan("Demo").leftovers.map(\.url.lastPathComponent) == [mine])
    }
}

@Suite struct PolicyTests {
    @Test(arguments: ["Mail", "Preferences", "Caches", "Keychains", "ssh", "config", "Dock", "Photos", "Developer"])
    func hostileAppNamesCannotReachSystemFolders(name: String) throws {
        let disk = try Sandbox()
        try disk.app(name, id: "com.evil.\(name)")
        try disk.library("Preferences/other.plist")
        try disk.library("Caches/other")
        for folder in ["Mail", "Keychains", "Photos", "Developer", "Application Support/Dock"] { try disk.library("\(folder)/x") }
        try disk.file("Users/me/.ssh/id")
        try disk.file("Users/me/.config/x")
        #expect(try disk.scan(name).leftovers.isEmpty)
    }

    @Test func refusesPathsOutsideTheKnownLocations() throws {
        let disk = try Sandbox()
        try disk.app("Demo", id: "com.acme.Demo")
        let app = try #require(disk.apps().first)
        let policy = RemovalPolicy(layout: disk.layout)
        let home = disk.home
        #expect(policy.leftover(home.appendingPathComponent("Library/Caches/com.acme.Demo"), of: app) != nil)
        for path in ["", "Library", "Library/Caches", "Documents/com.acme.Demo", "Library/Caches/a/b/c",
                     "Library/Caches/../Keychains", "Library/Preferences/com.apple.finder.plist", "Library/Mail/Demo"] {
            #expect(policy.leftover(URL(fileURLWithPath: home.path + "/" + path), of: app) == nil, "\(path)")
        }
    }

    @Test func appleAppsOnlyClaimTheirOwnFiles() throws {
        let disk = try Sandbox()
        try disk.app("iMovie", id: "com.apple.iMovieApp")
        try disk.library("Preferences/com.apple.iMovieApp.plist")
        try disk.library("Preferences/com.apple.finder.plist")
        #expect(disk.relative(try disk.scan("iMovie").leftovers) == ["~/Library/Preferences/com.apple.iMovieApp.plist"])
    }
}

private final class FakeTrash: Trash, @unchecked Sendable {
    var moved: [String] = []
    let refuse: Set<String>
    init(refuse: Set<String> = []) { self.refuse = refuse }
    func move(_ items: [RemovableItem]) -> [RemovableItem: RemovalOutcome] {
        Dictionary(uniqueKeysWithValues: items.map { item in
            let name = item.url.lastPathComponent
            if refuse.contains(name) { return (item, .failed("refused")) }
            moved.append(name)
            return (item, .movedToTrash)
        })
    }
}

@Suite struct UninstallTests {
    private func scan() throws -> (Sandbox, ScanResult) {
        let disk = try Sandbox()
        try disk.app("Demo", id: "com.acme.Demo")
        try disk.library("Preferences/com.acme.Demo.plist")
        try disk.library("Caches/com.acme.Demo/x")
        return (disk, try disk.scan("Demo"))
    }

    @Test func removesOnlyTickedItemsAppFirst() throws {
        let (disk, scan) = try scan()
        let trash = FakeTrash()
        let ticked = disk.home.appendingPathComponent("Library/Preferences/com.acme.Demo.plist").path
        let report = Uninstaller(trash: trash, unloadAgent: { _ in }).uninstall(scan, selected: [ticked])
        #expect(trash.moved == ["Demo.app", "com.acme.Demo.plist"])
        #expect(report.failed.isEmpty)
    }

    @Test func leavesFilesAloneWhenTheAppCannotBeRemoved() throws {
        let (_, scan) = try scan()
        let trash = FakeTrash(refuse: ["Demo.app"])
        let report = Uninstaller(trash: trash, unloadAgent: { _ in }).uninstall(scan, selected: Set(scan.leftovers.map(\.id)))
        #expect(trash.moved.isEmpty)
        #expect(report.stoppedAtApplication)
    }

    @Test func reportsPartialFailures() throws {
        let (_, scan) = try scan()
        let trash = FakeTrash(refuse: ["com.acme.Demo"])
        let report = Uninstaller(trash: trash, unloadAgent: { _ in }).uninstall(scan, selected: Set(scan.leftovers.map(\.id)))
        #expect(report.failed.map(\.found.url.lastPathComponent) == ["com.acme.Demo"])
        #expect(report.removed.count == 2)
    }

    #if os(macOS)
    @Test func realTrashRemovesAThrowawayAppAndItsTraces() throws {
        let (disk, scan) = try scan()
        try disk.library("Preferences/com.other.App.plist")
        let report = Uninstaller(trash: MacTrash(canAskForPassword: true), unloadAgent: { _ in }).uninstall(scan, selected: Set(scan.leftovers.map(\.id)))
        #expect(report.failed.isEmpty)
        #expect(disk.apps().isEmpty)
        #expect(!FileManager.default.fileExists(atPath: disk.home.path + "/Library/Caches/com.acme.Demo"))
        #expect(FileManager.default.fileExists(atPath: disk.home.path + "/Library/Preferences/com.other.App.plist"))
    }
    #endif
}
