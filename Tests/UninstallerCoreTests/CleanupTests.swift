import Foundation
import Testing
@testable import UninstallerCore

/// Files made during a test are a year old, because the clock runs a year ahead.
private let testClock = FileClock(now: { Date().addingTimeInterval(365 * day) }, lastOpened: { _ in nil }, recorded: { _ in [] })
private let day: TimeInterval = 24 * 60 * 60

private final class RecordingTrash: Trash, @unchecked Sendable {
    var moved: [String] = []
    let onMove: ([RemovableItem]) -> Void
    init(onMove: @escaping ([RemovableItem]) -> Void = { _ in }) { self.onMove = onMove }

    func move(_ items: [RemovableItem]) -> [RemovableItem: RemovalOutcome] {
        onMove(items)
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

    /// Sets when a file was last changed, and read if given, counted back from the test clock.
    func age(_ path: String, days: Double, readDaysAgo: Double? = nil) throws {
        func time(_ days: Double) -> timeval {
            timeval(tv_sec: .init(testClock.now().timeIntervalSince1970 - days * day), tv_usec: 0)
        }
        let times = [time(readDaysAgo ?? days), time(days)]
        try #require(utimes(root.appendingPathComponent(path).path, times) == 0)
    }

    func bigFile(_ path: String) throws {
        let handle = try FileHandle(forWritingTo: file(path))
        try handle.truncate(atOffset: 30_000_000)
        try handle.close()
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
            "Library/Caches/com.apple.Safari/a", "Library/Caches/CloudKit/a", "Library/Caches/FamilyCircle/a", "Library/Caches/Metadata/a", "Library/Caches/Music/a", "Library/Caches/.hidden",
            "Library/Logs/com.apple.thing/a.log", "Library/Logs/CoreSimulator/a.log", "Library/Developer/Xcode/Archives/a",
            "Library/Developer/CoreSimulator/a", ".cache/huggingface/model", "Library/Caches/llama.cpp/model", "Library/Caches/JetBrains/Idea2026.1/LocalHistory/a", ".lmstudio/model", ".ssh/id", ".config/a", "notes.txt",
            "Downloads/.localized",
        ]
        try decoys.forEach { try disk.file("Users/me/" + $0) }
        try ["Library/Caches/other/a", "Library/Logs/a.log", "private/tmp/a", "var/C/com.acme.Demo/a", "var/T/com.apple.thing/a", "var/T/AppTranslocation/a"]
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

    @Test func aPartialDownloadIsListedOnce() throws {
        let disk = try Sandbox()
        try disk.file("Users/me/Downloads/film.mkv.part")
        #expect(disk.offers() == [.partialDownload: ["~/Downloads/film.mkv.part"]])
    }

    @Test func aNewTemporaryFileWithAnOldDateStays() throws {
        let disk = try Sandbox()
        try disk.file("var/T/unpacked.txt")
        #expect(disk.offers() == [.temporary: ["var/T/unpacked.txt"]])
        var today = testClock
        today.now = { Date() }
        try disk.age("var/T/unpacked.txt", days: 365 + 30)
        #expect(disk.offers(today) == [:])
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

    @Test func readingAFileKeepsADownload() throws {
        let disk = try Sandbox()
        try disk.file("Users/me/Downloads/book.pdf")
        try disk.age("Users/me/Downloads/book.pdf", days: 300, readDaysAgo: 200)
        #expect(disk.offers() == [.oldDownload: ["~/Downloads/book.pdf"]])
        try disk.age("Users/me/Downloads/book.pdf", days: 300, readDaysAgo: 100)
        #expect(disk.offers() == [:])
    }

    @Test func appCachesWithModelsStay() throws {
        let disk = try Sandbox()
        try disk.app("Buzz", id: "com.acme.buzz")
        try disk.app("Demo", id: "com.acme.Demo")
        try disk.bigFile("Users/me/Library/Caches/Buzz/models/small.pt")
        try disk.bigFile("Users/me/Library/Caches/com.acme.Demo/video.cache")
        try disk.library("Caches/com.acme.Demo/index")
        #expect(disk.offers() == [.appCache: ["~/Library/Caches/com.acme.Demo"]])
    }

    @Test(arguments: ["Browser/Cookies", "Default/Login Data", "Local Storage/leveldb/a", "Profiles/x/logins.json"])
    func appCachesWithABrowserProfileStay(file: String) throws {
        let disk = try Sandbox()
        try disk.app("Spotify", id: "com.spotify.client")
        try disk.library("Caches/com.spotify.client/Data/a")
        try disk.library("Caches/com.mystery.client/Data/a")
        #expect(disk.cleanup().items.count == 2)
        try disk.library("Caches/com.spotify.client/\(file)")
        try disk.library("Caches/com.mystery.client/\(file)")
        #expect(disk.offers() == [:])
    }

    /// Homebrew, pip, uv and npm have no window to tell whether they are running.
    @Test func aDeveloperCacheInUseStays() throws {
        let disk = try Sandbox()
        try disk.library("Caches/Homebrew/downloads/a")
        try disk.age("Users/me/Library/Caches/Homebrew/downloads/a", days: 1.0 / 24)
        #expect(disk.offers() == [.developerCache: ["~/Library/Caches/Homebrew"]])
        try disk.age("Users/me/Library/Caches/Homebrew/downloads/a", days: 1.0 / 24 / 60)
        #expect(disk.offers() == [:])
    }

    @Test func theClosestAppOwnsACache() throws {
        let disk = try Sandbox()
        try disk.app("Chrome", id: "com.google.Chrome")
        try disk.app("Canary", id: "com.google.Chrome.canary")
        try disk.app("Android Studio", id: "com.google.android.studio")
        try ["com.google.Chrome.canary/a", "Google/Chrome/a", "Google/AndroidStudio2026.1/a"].forEach { try disk.library("Caches/" + $0) }
        let owners = Dictionary(uniqueKeysWithValues: disk.cleanup().items.map { ($0.name, Set($0.owners.map(\.name))) })
        #expect(owners == [
            "com.google.Chrome.canary": ["Canary"], "Chrome": ["Chrome"],
            "AndroidStudio2026.1": ["Chrome", "Canary", "Android Studio"],
        ])
    }

    @Test func onlyUncertainKindsWaitForADecision() {
        #expect(CleanupKind.allCases.filter(\.needsDecision) == [.oldDownload, .unknownCache])
    }

    #if os(macOS)
    /// macOS runs a downloaded app from a read-only disk mounted in the temporary folder.
    @Test func mountedDisksStay() throws {
        let disk = try Sandbox()
        try disk.file("var/T/plain/a")
        let mount = disk.root.appendingPathComponent("var/T/holder/disk")
        try FileManager.default.createDirectory(at: mount, withIntermediateDirectories: true)
        func hdiutil(_ arguments: String...) throws {
            let tool = try Process.run(URL(fileURLWithPath: "/usr/bin/hdiutil"), arguments: arguments + ["-quiet"])
            tool.waitUntilExit()
            try #require(tool.terminationStatus == 0)
        }
        let image = disk.root.appendingPathComponent("disk.dmg").path
        try hdiutil("create", "-size", "4m", "-fs", "HFS+", "-volname", "Demo", image)
        try hdiutil("attach", image, "-mountpoint", mount.path, "-nobrowse")
        let offers = disk.offers()
        try hdiutil("detach", mount.path, "-force")
        #expect(offers == [.temporary: ["var/T/plain"]])
    }
    #endif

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
        #expect(disk.cleanup().unreadable.map(\.path) == [downloads.path])
    }
}

@Suite struct CleanupPolicyTests {
    @Test(arguments: CleanupKind.allCases)
    func everyKindIsRefusedOutsideItsFolders(kind: CleanupKind) throws {
        let disk = try Sandbox()
        let policy = RemovalPolicy(layout: disk.layout)
        for path in ["Documents/a.part", "Documents/a", "Library/Preferences/com.acme.Demo.plist", "Library/Caches/com.apple.Safari/a",
                     "Library/Caches/com.apple.dock.db", "Library/Application Support/a", "Library/Caches/a/b/c", "Downloads/a/b", "Library/Developer/Xcode/Archives", "a"] {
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
    private func clean(_ disk: Sandbox, _ scan: CleanupScan, open: Set<String> = []) -> (RecordingTrash, CleanupReport) {
        let trash = RecordingTrash()
        return (trash, Cleaner(layout: disk.layout, trash: trash, clock: testClock).clean(scan.items) { open.contains($0.bundleID ?? "") })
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
        try disk.file("var/T/com.spotify.client/a")
        let (trash, report) = clean(disk, disk.cleanup(), open: ["com.spotify.client"])
        #expect(trash.moved == ["Firefox"])
        #expect(report.failed.map(\.outcome) == [.failed("Spotify is open."), .failed("Spotify is open.")])
    }

    @Test func eachItemIsCheckedRightBeforeItMoves() throws {
        let disk = try Sandbox()
        for name in ["a", "b"] { try disk.file("Users/me/Downloads/\(name).zip") }
        let scan = disk.cleanup()
        let trash = RecordingTrash { _ in try? disk.age("Users/me/Downloads/b.zip", days: 0) }
        let report = Cleaner(layout: disk.layout, trash: trash, clock: testClock).clean(scan.items) { _ in false }
        #expect(trash.moved == ["a.zip"])
        #expect(report.failed.map(\.outcome) == [.failed("It changed after the scan.")])
    }

    @Test func xcodeOwnsItsBuildCacheWhereverItRunsFrom() throws {
        let disk = try Sandbox()
        try disk.library("Developer/Xcode/DerivedData/a")
        let item = try #require(disk.cleanup().items.first)
        #expect(item.owners.map(\.name) == ["Xcode"])
        #expect(item.name == "Xcode")
    }

    #if os(macOS)
    @Test func realTrashTakesOldDownloadsWithoutAskingForAPassword() throws {
        let disk = try Sandbox()
        try disk.file("Users/me/Downloads/Cleaner Demo.zip")
        try disk.file("Users/me/Documents/keep.txt")
        let cleaner = Cleaner(layout: disk.layout, trash: MacTrash(canAskForPassword: false), clock: testClock)
        let report = cleaner.clean(disk.cleanup().items) { _ in false }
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
