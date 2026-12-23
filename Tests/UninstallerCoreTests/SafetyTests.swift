import Foundation
import Testing
@testable import UninstallerCore

@Suite struct OwnershipTests {
    @Test func shorterIdentifierDoesNotShareAMoreSpecificAppsFiles() throws {
        let disk = try Sandbox()
        try disk.app("Chrome", id: "com.google.Chrome")
        try disk.app("Canary", id: "com.google.Chrome.canary")
        try disk.library("Preferences/com.google.Chrome.canary.plist")
        #expect(try disk.scan("Canary").leftovers.map(\.isPreselected) == [true])
    }

    @Test func releaseChannelsAreOtherAppsEvenWhenNotFound() throws {
        let disk = try Sandbox()
        try disk.app("Chrome", id: "com.google.Chrome")
        try disk.library("Preferences/com.google.Chrome.canary.plist")
        try disk.library("Caches/com.google.Chrome.beta/x")
        #expect(try disk.scan("Chrome").leftovers.isEmpty)
    }

    private func scanWord(_ disk: Sandbox, excel: URL) throws -> FoundItem {
        try disk.app("Word", id: "com.microsoft.Word", groups: ["UBF8T346G9.Office"])
        try disk.library("Group Containers/UBF8T346G9.Office/data")
        #expect(!disk.apps().contains { $0.url == excel })
        return try #require(try disk.scan("Word").leftovers.first)
    }

    @Test func appsMovedToAnotherDiskAndLinkedStillShare() throws {
        let disk = try Sandbox()
        let excel = try disk.app("Excel", id: "com.microsoft.Excel", in: "Volumes/Big", groups: ["UBF8T346G9.Office"])
        try FileManager.default.createDirectory(at: disk.root.appendingPathComponent("Applications"), withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(at: disk.root.appendingPathComponent("Applications/Excel.app"), withDestinationURL: excel)
        #expect(try scanWord(disk, excel: excel).sharedWith == ["Excel"])
    }

    @Test func deeplyNestedAppsStillShare() throws {
        let disk = try Sandbox()
        let excel = try disk.app("Excel", id: "com.microsoft.Excel", in: "Applications/Utilities/Suite/Core", groups: ["UBF8T346G9.Office"])
        #expect(try scanWord(disk, excel: excel).sharedWith == ["Excel"])
    }

    @Test func aLinkToTheAppIsNotAnotherOwner() throws {
        let disk = try Sandbox()
        let demo = try disk.app("Demo", id: "com.acme.Demo")
        try disk.library("Preferences/com.acme.Demo.plist")
        let folder = disk.home.appendingPathComponent("Applications")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(at: folder.appendingPathComponent("Demo.app"), withDestinationURL: demo)
        #expect(try disk.scan("Demo").leftovers.map(\.isPreselected) == [true])
    }

    @Test func linkedApplicationsFolderDoesNotListAppsTwice() throws {
        let disk = try Sandbox()
        try disk.app("Demo", id: "com.acme.Demo")
        try disk.library("Preferences/com.acme.Demo.plist")
        try FileManager.default.createSymbolicLink(
            at: disk.home.appendingPathComponent("Applications"), withDestinationURL: disk.root.appendingPathComponent("Applications"))
        #expect(disk.apps().count == 1)
        #expect(try disk.scan("Demo").leftovers.map(\.isPreselected) == [true])
    }

    @Test func copyOfASystemAppDoesNotOwnTheSystemAppsFiles() throws {
        let disk = try Sandbox()
        try disk.app("Old Calculator", id: "com.apple.calculator")
        try disk.app("Calculator", id: "com.apple.calculator", in: "System/Applications")
        try disk.library("Preferences/com.apple.calculator.plist")
        let item = try #require(try disk.scan("Old Calculator").leftovers.first)
        #expect(item.sharedWith == ["Calculator"])
        #expect(!item.isPreselected)
    }

    @Test func declaredToolsCannotClaimAppleContainers() throws {
        let disk = try Sandbox()
        try disk.app("Demo", id: "com.acme.Demo", info: ["SMPrivilegedExecutables": ["com.apple.mail": "x"]])
        try disk.plist(disk.home.appendingPathComponent("Library/Containers/\(UUID())/.com.apple.containermanagerd.metadata.plist"),
                       ["MCMMetadataIdentifier": "com.apple.mail"])
        #expect(try disk.scan("Demo").leftovers.isEmpty)
    }

    @Test func launchItemThatClimbsOutOfTheAppIsNotItsOwn() throws {
        let disk = try Sandbox()
        let app = try disk.app("Demo", id: "com.acme.Demo")
        try disk.plist(disk.home.appendingPathComponent("Library/LaunchAgents/other.plist"),
                       ["Program": app.path + "/../Other.app/Contents/MacOS/Other"])
        #expect(try disk.scan("Demo").leftovers.isEmpty)
    }
}

@Suite struct FinderFallbackTests {
    private struct Refused: Error {}

    private func items() throws -> (Sandbox, [RemovableItem]) {
        let disk = try Sandbox()
        try disk.app("Demo", id: "com.acme.Demo")
        try disk.library("Caches/com.acme.Demo/x")
        try disk.library("Preferences/com.acme.Demo.plist")
        return (disk, try disk.scan("Demo").leftovers.map(\.item))
    }

    @Test func itemsAlreadyGoneAreNotReportedAsMovedOrSentToFinder() throws {
        let (disk, items) = try items()
        defer { withExtendedLifetime(disk) {} }
        try FileManager.default.removeItem(at: items[0].url)
        var asked: [URL] = []
        let outcomes = moveToTrash(items, directly: { _ in throw Refused() }, throughFinder: { urls in
            asked = urls
            urls.forEach { try? FileManager.default.removeItem(at: $0) }
            return nil
        })
        #expect(asked == [items[1].url])
        #expect(outcomes[items[0]] != .movedToTrash)
        #expect(outcomes[items[1]] == .movedToTrash)
    }

    @Test func linksAreNeverSentToFinder() throws {
        let (disk, items) = try items()
        let target = try disk.file("Users/me/Documents/mine.txt")
        try FileManager.default.removeItem(at: items[0].url)
        try FileManager.default.createSymbolicLink(at: items[0].url, withDestinationURL: target)
        var asked: [URL] = []
        let outcomes = moveToTrash(items, directly: { _ in throw Refused() }, throughFinder: { asked = $0; return "cancelled" })
        #expect(asked == [items[1].url])
        #expect(outcomes[items[0]] != .movedToTrash)
        #expect(outcomes[items[1]] == .failed("cancelled"))
    }

    @Test func partialFinderFailureIsReportedPerItem() throws {
        let (disk, items) = try items()
        defer { withExtendedLifetime(disk) {} }
        let outcomes = moveToTrash(items, directly: { _ in throw Refused() }, throughFinder: { urls in
            try? FileManager.default.removeItem(at: urls[0])
            return "stopped"
        })
        #expect(outcomes == [items[0]: .movedToTrash, items[1]: .failed("stopped")])
    }
}
