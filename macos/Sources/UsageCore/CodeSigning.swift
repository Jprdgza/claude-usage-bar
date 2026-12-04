import Foundation
import Security

/// Code-signature checks with the Security framework: the app's own bundle before it reads secrets
/// (F4), and the Claude Code binary it runs (F6).
public enum CodeSigning {
    public struct Result: Sendable, Equatable {
        public var valid: Bool
        /// The signature's code-directory flags (0x10000 = hardened runtime), when readable.
        public var flags: UInt32?
        public var teamID: String?
        public var problem: String?
        public var hardenedRuntime: Bool { (flags ?? 0) & 0x10000 != 0 }
    }

    /// Checks the signature of the code at `url` (an .app bundle or a single executable), optionally
    /// against a requirement string such as `anchor apple generic and certificate leaf[subject.OU] = "X"`.
    public static func check(_ url: URL, requirement: String? = nil) -> Result {
        var code: SecStaticCode?
        var status = SecStaticCodeCreateWithPath(url as CFURL, [], &code)
        guard status == errSecSuccess, let code else { return Result(valid: false, problem: "can't read signature (\(status))") }
        var req: SecRequirement?
        if let requirement {
            status = SecRequirementCreateWithString(requirement as CFString, [], &req)
            guard status == errSecSuccess else { return Result(valid: false, problem: "bad requirement (\(status))") }
        }
        let flags = SecCSFlags(rawValue: kSecCSCheckAllArchitectures | kSecCSStrictValidate | kSecCSCheckNestedCode)
        status = SecStaticCodeCheckValidity(code, flags, req)
        var info: CFDictionary?
        SecCodeCopySigningInformation(code, SecCSFlags(rawValue: kSecCSSigningInformation), &info)
        let dict = info as? [String: Any]
        let codeFlags = (dict?[kSecCodeInfoFlags as String] as? NSNumber)?.uint32Value
        let team = dict?[kSecCodeInfoTeamIdentifier as String] as? String
        return Result(valid: status == errSecSuccess, flags: codeFlags, teamID: team,
                      problem: status == errSecSuccess ? nil : "signature check failed (\(status))")
    }
}
