import Foundation
import Testing
@testable import UninstallerCore

/// Files made during a test are a year old, because the clock runs a year ahead.
private let testClock = FileClock(now: { Date().addingTimeInterval(365 * day) }, lastOpened: { _ in nil }, recorded: { _ in [] })
private let day: TimeInterval = 24 * 60 * 60

private final class RecordingTrash: Trash, @unchecked Sendable {
    var moved: [String] = []
    func move(_ items: [RemovableItem]) -> [RemovableItem: RemovalOutcome] {
        moved += items.map(\.url.lastPathComponent)
        return Dictionary(uniqueKeysWithValues: items.map { ($0, .movedToTrash) })
    }
}

private extension Sandbox {
    func cleanup(_ clock: FileClock = testClock) -> CleanupScan {
        CleanupScanner(layout: layout, clock: clock).scan()
    }

    /// Paths by kind, relative to the fake disk.
    func offers(_ clock: FileClock = testClock) -> [CleanupKind: Set<String>] {
        Dictionary(grouping: cleanup(clock).items, by: \.kind).mapValues { items in
            Set(items.map { String($0.url.path.dropFirst(root.path.count + 1)).replacingOccurrences(of: "Users/me/", with: "~/") })
        }
    }

    /// Sets the date a file was last changed, counted back from the test clock.
    func age(_ path: String, days: Double) throws {
        let date = testClock.now().addingTimeInterval(-days * day)
        try FileManager.default.setAttributes([.modificationDate: date], ofItemAtPath: root.appendingPathComponent(path).path)
    }
}

@Suite struct CleanupScannerTests {
    @Test func sortsCachesByWhoOwnsThem() throws {
        let disk = try Sandbox()
        try disk.app("Spotify", id: "com.spotify.client")
        try disk.app("Google Chrome", id: "com.google.Chrome")
        try disk.app("Firefox", id: "org.mozilla.firefox")
        try ["com.spotify.client/a", "com.spotify.client.installer/a", "Firefox/a", "Google/Chrome/a", "Google/Other/a",
             "Mystery/a", "com.gone.App/a", "Homebrew/a", "pip/a"].forEach { try disk.library("Caches/" + $0) }
        try [".cache/uv/a", ".cache/gh/a", ".npm/_cacache/a", ".npm/_logs/a", "Library/Developer/Xcode/DerivedData/a"]
            .forEach { try disk.file("Users/me/" + $0) }

        let offers = disk.offers()
        #expect(offers[.appCache] == [
            "~/Library/Caches/com.spotify.client", "~/Library/Caches/com.spotify.client.installer",
            "~/Library/Caches/Firefox", "~/Library/Caches/Google/Chrome",
        ])
        #expect(offers[.unknownCache] == [
            "~/Library/Caches/Mystery", "~/Library/Caches/com.gone.App", "~/Library/Caches/Google/Other", "~/.cache/gh",
        ])
        #expect(offers[.developerCache] == [
            "~/Library/Caches/Homebrew", "~/Library/Caches/pip", "~/.cache/uv", "~/.npm/_cacache", "~/Library/Developer/Xcode/DerivedData",
        ])
    }

    @Test func neverOffersWhatThePlanExcludes() throws {
        let disk = try Sandbox()
        try disk.app("Demo", id: "com.acme.Demo")
        try disk.app("Music", id: "com.apple.Music", in: "System/Applications")
        let decoys = [
            "Documents/taxes.pdf", "Desktop/old.txt", "Pictures/a.jpg", "Movies/a.mov", "Music/a.mp3",
            "Library/Mail/a", "Library/Messages/a", "Library/Mobile Documents/a", "Library/Preferences/com.acme.Demo.plist",
            "Library/Containers/com.acme.Demo/Data/Library/Caches/a", "Library/Application Support/Demo/a", "Library/Cookies/a",
            "Library/Caches/com.apple.Safari/a", "Library/Caches/CloudKit/a", "Library/Caches/Music/a", "Library/Caches/.hidden",
            "Library/Logs/com.apple.thing/a.log", "Library/Logs/CoreSimulator/a.log", "Library/Developer/Xcode/Archives/a",
            "Library/Developer/CoreSimulator/a", ".cache/huggingface/model", ".lmstudio/model", ".ssh/id", ".config/a", "notes.txt",
            "Downloads/.localized",
        ]
        try decoys.forEach { try disk.file("Users/me/" + $0) }
        try ["Library/Caches/other/a", "Library/Logs/a.log", "private/tmp/a", "var/C/com.acme.Demo/a", "var/T/com.apple.thing/a"]
            .forEach { try disk.file($0) }
        #expect(disk.offers() == [:])
    }

    @Test func ageDecidesWhatIsOld() throws {
        let disk = try Sandbox()
        for (name, days) in [("fresh", 1.0), ("week", 6.5), ("old", 7.5)] {
            try disk.file("Users/me/Downloads/\(name).crdownload")
            try disk.age("Users/me/Downloads/\(name).crdownload", days: days)
        }
        for (name, days) in [("recent", 29.0), ("old", 31.0)] {
            try disk.library("Logs/\(name).log")
            try disk.age("Users/me/Library/Logs/\(name).log", days: days)
        }
        let offers = disk.offers()
        #expect(offers[.partialDownload] == ["~/Downloads/old.crdownload"])
        #expect(offers[.log] == ["~/Library/Logs/old.log"])
        #expect(offers[.oldDownload] == nil)
    }

    @Test func oneRecentFileKeepsItsWholeFolder() throws {
        let disk = try Sandbox()
        try disk.file("Users/me/Downloads/project/deep/a.txt")
        try disk.file("var/T/work/deep/a.txt")
        #expect(disk.offers() == [.oldDownload: ["~/Downloads/project"], .temporary: ["var/T/work"]])
        try disk.age("Users/me/Downloads/project/deep/a.txt", days: 100)
        try disk.age("var/T/work/deep/a.txt", days: 1)
        #expect(disk.offers() == [:])
    }

    @Test func openingOrAddingAFileKeepsADownload() throws {
        let disk = try Sandbox()
        let recent = testClock.now().addingTimeInterval(-10 * day)
        try disk.file("Users/me/Downloads/folder/opened.pdf")
        try disk.file("Users/me/Downloads/added.pdf")
        try disk.file("Users/me/Downloads/old.pdf")
        var clock = testClock
        clock.lastOpened = { $0.hasSuffix("opened.pdf") ? recent : nil }
        clock.recorded = { $0.lastPathComponent == "added.pdf" ? [recent] : [] }
        #expect(disk.offers(clock) == [.oldDownload: ["~/Downloads/old.pdf"]])
    }

    @Test func oldFilesInABusyLogFolderAreOfferedOneByOne() throws {
        let disk = try Sandbox()
        try disk.library("Logs/Demo/current.log")
        try disk.library("Logs/Demo/2025.log")
        try disk.library("Logs/Idle/a.log")
        try disk.library("Logs/DiagnosticReports/Demo-2025-01-01-000000.ips")
        try disk.age("Users/me/Library/Logs/Demo/current.log", days: 1)
        #expect(disk.offers() == [.log: [
            "~/Library/Logs/Demo/2025.log", "~/Library/Logs/Idle", "~/Library/Logs/DiagnosticReports/Demo-2025-01-01-000000.ips",
        ]])
    }

    @Test func linksAreNeitherOfferedNorFollowed() throws {
        let disk = try Sandbox()
        try disk.file("Users/me/Documents/a")
        let documents = disk.home.appendingPathComponent("Documents")
        try FileManager.default.createDirectory(at: disk.home.appendingPathComponent("Library/Caches"), withIntermediateDirectories: true)
        for link in ["Downloads", ".cache", "Library/Caches/link", "Library/Logs"] {
            try FileManager.default.createSymbolicLink(at: disk.home.appendingPathComponent(link), withDestinationURL: documents)
        }
        #expect(disk.offers() == [:])
    }

    @Test func aSocketMeansTheFolderIsInUse() throws {
        let disk = try Sandbox()
        try disk.file("var/T/agent/a")
        try #require(mkfifo(disk.root.appendingPathComponent("var/T/agent/pipe").path, 0o600) == 0)
        #expect(disk.offers() == [:])
    }

    @Test func unreadableFoldersAreReported() throws {
        let disk = try Sandbox()
        try disk.file("Users/me/Downloads/a")
        let downloads = disk.home.appendingPathComponent("Downloads")
        try FileManager.default.setAttributes([.posixPermissions: 0], ofItemAtPath: downloads.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: downloads.path) }
        guard getuid() != 0 else { return }
        #expect(disk.cleanup().unreadable == [downloads])
    }
}

@Suite struct CleanupPolicyTests {
    @Test(arguments: CleanupKind.allCases)
    func everyKindIsRefusedOutsideItsFolders(kind: CleanupKind) throws {
        let disk = try Sandbox()
        let policy = RemovalPolicy(layout: disk.layout)
        for path in ["Documents/a.part", "Documents/a", "Library/Preferences/com.acme.Demo.plist", "Library/Caches/com.apple.Safari/a",
                     "Library/Application Support/a", "Library/Caches/a/b/c", "Downloads/a/b", "Library/Developer/Xcode/Archives", "a"] {
            let url = try disk.file("Users/me/" + path)
            #expect(policy.cleanup(url, as: kind, clock: testClock) == nil, "\(path)")
        }
        for folder in ["", "Library", "Library/Caches", "Library/Logs", "Downloads", "Library/Caches/../../Documents"] {
            let url = URL(fileURLWithPath: disk.home.path + "/" + folder)
            #expect(policy.cleanup(url, as: kind, clock: testClock) == nil, "\(folder)")
        }
    }
}

@Suite struct CleanerTests {
    private func clean(_ disk: Sandbox, _ scan: CleanupScan, open: Set<InstalledApp.ID> = []) -> (RecordingTrash, CleanupReport) {
        let trash = RecordingTrash()
        return (trash, Cleaner(layout: disk.layout, trash: trash, clock: testClock).clean(scan.items, openApps: open))
    }

    @Test func leavesFilesThatChangedAfterTheScan() throws {
        let disk = try Sandbox()
        for name in ["same", "changed", "gone"] { try disk.file("Users/me/Downloads/\(name).zip") }
        let scan = disk.cleanup()
        #expect(scan.items.count == 3)
        try disk.age("Users/me/Downloads/changed.zip", days: 0)
        try FileManager.default.removeItem(at: disk.home.appendingPathComponent("Downloads/gone.zip"))

        let (trash, report) = clean(disk, scan)
        #expect(trash.moved == ["same.zip"])
        let reasons = Dictionary(uniqueKeysWithValues: report.failed.map { ($0.found.url.lastPathComponent, $0.outcome) })
        #expect(reasons == ["changed.zip": .failed("It changed after the scan."), "gone.zip": .failed("It was already gone.")])
    }

    @Test func leavesItemsSwappedForALink() throws {
        let disk = try Sandbox()
        let url = try disk.file("Users/me/Downloads/a.zip")
        let target = try disk.file("Users/me/Documents/mine")
        let scan = disk.cleanup()
        try FileManager.default.removeItem(at: url)
        try FileManager.default.createSymbolicLink(at: url, withDestinationURL: target)
        #expect(clean(disk, scan).0.moved.isEmpty)
    }

    @Test func leavesCachesOfOpenApps() throws {
        let disk = try Sandbox()
        try disk.app("Spotify", id: "com.spotify.client")
        try disk.app("Firefox", id: "org.mozilla.firefox")
        try disk.library("Caches/com.spotify.client/a")
        try disk.library("Caches/Firefox/a")
        let spotify = try #require(disk.apps().first { $0.name == "Spotify" })
        let (trash, report) = clean(disk, disk.cleanup(), open: [spotify.id])
        #expect(trash.moved == ["Firefox"])
        #expect(report.failed.map(\.outcome) == [.failed("Spotify is open.")])
    }

    @Test func xcodeOwnsItsBuildCache() throws {
        let disk = try Sandbox()
        try disk.app("Xcode", id: "com.apple.dt.Xcode")
        try disk.library("Developer/Xcode/DerivedData/a")
        #expect(disk.cleanup().items.map { $0.owners.map(\.name) } == [["Xcode"]])
    }

    #if os(macOS)
    @Test func realTrashTakesOldDownloadsWithoutAskingForAPassword() throws {
        let disk = try Sandbox()
        try disk.file("Users/me/Downloads/Cleaner Demo.zip")
        try disk.file("Users/me/Documents/keep.txt")
        let cleaner = Cleaner(layout: disk.layout, trash: MacTrash(canAskForPassword: false), clock: testClock)
        let report = cleaner.clean(disk.cleanup().items, openApps: [])
        #expect(report.failed.isEmpty)
        #expect(report.removed.count == 1)
        #expect(!FileManager.default.fileExists(atPath: disk.home.path + "/Downloads/Cleaner Demo.zip"))
        #expect(FileManager.default.fileExists(atPath: disk.home.path + "/Documents/keep.txt"))
    }

    @Test func readsTheDatesMacOSKeeps() throws {
        let disk = try Sandbox()
        let file = try disk.file("Users/me/Downloads/a.pdf")
        #expect(FileClock.lastOpened(file.path) == nil)
        var opened = timespec(tv_sec: 1_700_000_000, tv_nsec: 0)
        try #require(setxattr(file.path, "com.apple.lastuseddate#PS", &opened, MemoryLayout<timespec>.size, 0, 0) == 0)
        #expect(FileClock.lastOpened(file.path) == Date(timeIntervalSince1970: 1_700_000_000))
        let added = try #require(FileClock.recorded(file).max())
        #expect(abs(added.timeIntervalSinceNow) < 60)
    }
    #endif

    @Test func refusedItemsStayWhenFinderMayNotBeAsked() throws {
        struct Refused: Error {}
        let disk = try Sandbox()
        try disk.file("Users/me/Downloads/a.zip")
        let items = disk.cleanup().items.map(\.item)
        let outcomes = moveToTrash(items, directly: { _ in throw Refused() }, throughFinder: nil)
        #expect(outcomes.values.contains(.movedToTrash) == false)
    }
}
