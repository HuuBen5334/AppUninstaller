import Foundation
#if canImport(Security)
import Security
#endif

public struct CodeSignature: Sendable {
    public var appGroups: Set<String>

    public init(appGroups: Set<String> = []) {
        self.appGroups = appGroups
    }

    #if canImport(Security)
    public static func read(_ bundle: URL) -> CodeSignature {
        var code: SecStaticCode?
        guard SecStaticCodeCreateWithPath(bundle as CFURL, [], &code) == errSecSuccess, let code else {
            return CodeSignature()
        }
        var information: CFDictionary?
        let flags = SecCSFlags(rawValue: kSecCSSigningInformation)
        guard SecCodeCopySigningInformation(code, flags, &information) == errSecSuccess,
              let values = information as? [String: Any],
              let entitlements = values[kSecCodeInfoEntitlementsDict as String] as? [String: Any]
        else { return CodeSignature() }
        let groups = entitlements["com.apple.security.application-groups"] as? [String] ?? []
        return CodeSignature(appGroups: Set(groups))
    }
    #else
    public static func read(_ bundle: URL) -> CodeSignature { CodeSignature() }
    #endif
}
