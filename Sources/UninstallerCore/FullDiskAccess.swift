import Foundation

public enum FullDiskAccess: Sendable {
    case granted
    case denied
    /// None of the protected files exist on this version of macOS.
    case unknown

    /// Files only an app with Full Disk Access can open. Which ones exist depends on the macOS version.
    public static func protectedFiles(home: URL) -> [URL] {
        let database = "Library/Application Support/com.apple.TCC/TCC.db"
        return [
            URL(fileURLWithPath: "/" + database),
            home.appendingPathComponent(database),
            home.appendingPathComponent("Library/Safari"),
        ]
    }

    public static func check(_ files: [URL], opening: (URL) -> Int32 = openingError) -> FullDiskAccess {
        for file in files {
            switch opening(file) {
            case 0: return .granted
            case EPERM: return .denied
            default: continue
            }
        }
        return .unknown
    }

    /// Zero when the file opens, otherwise the system's error number.
    public static func openingError(_ file: URL) -> Int32 {
        let descriptor = open(file.path, O_RDONLY)
        guard descriptor >= 0 else { return errno }
        close(descriptor)
        return 0
    }
}
