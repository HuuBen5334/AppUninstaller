// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "AppUninstaller",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "UninstallerCore"),
        .testTarget(name: "UninstallerCoreTests", dependencies: ["UninstallerCore"]),
    ]
)

#if os(macOS)
package.targets.append(.executableTarget(name: "AppUninstaller", dependencies: ["UninstallerCore"]))
package.targets.append(.testTarget(name: "AppUninstallerTests", dependencies: ["AppUninstaller", "UninstallerCore"]))
#endif
