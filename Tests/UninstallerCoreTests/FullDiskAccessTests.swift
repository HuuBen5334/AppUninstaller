import Foundation
import Testing
@testable import UninstallerCore

@Suite struct FullDiskAccessTests {
    private let files = ["a", "b"].map { URL(fileURLWithPath: "/" + $0) }

    private func check(_ errors: Int32...) -> FullDiskAccess {
        FullDiskAccess.check(files) { errors[files.firstIndex(of: $0)!] }
    }

    @Test func aMissingFileIsNotADenial() {
        #expect(check(ENOENT, ENOENT) == .unknown)
        #expect(check(ENOENT, 0) == .granted)
        #expect(check(ENOENT, EPERM) == .denied)
    }

    @Test func ordinaryFilePermissionsSayNothingAboutAccess() {
        #expect(check(EACCES, 0) == .granted)
        #expect(check(EACCES, EACCES) == .unknown)
    }

    @Test func theFirstClearAnswerWins() {
        #expect(check(0, EPERM) == .granted)
        #expect(check(EPERM, 0) == .denied)
    }

    @Test func reportsRealErrors() throws {
        let disk = try Sandbox()
        #expect(FullDiskAccess.openingError(try disk.file("here")) == 0)
        #expect(FullDiskAccess.openingError(disk.root.appendingPathComponent("missing")) == ENOENT)
    }
}
