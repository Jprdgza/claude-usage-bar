import CryptoKit
import Foundation

/// scheduled.json is a file anyone running as the user can edit, and a waiting job in it runs
/// `claude` in a folder or posts into a chat. So each job carries an HMAC made with a key kept in
/// the Keychain, and loading checks every job before it can run.
public enum QueueIntegrity {
    public static let maxTextLength = 20_000

    /// The bytes the MAC covers: the job with `mac` cleared, sorted keys, ISO-8601 dates (the same
    /// encoding scheduled.json uses, so a load/save round trip gives the same bytes).
    public static func canonical(_ job: ScheduledMessage) -> Data {
        var j = job
        j.mac = nil
        let e = JSONEncoder()
        e.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        e.dateEncodingStrategy = .iso8601
        return (try? e.encode(j)) ?? Data()
    }

    public static func mac(_ job: ScheduledMessage, key: SymmetricKey) -> String {
        Data(HMAC<SHA256>.authenticationCode(for: canonical(job), using: key)).base64EncodedString()
    }

    public static func signed(_ job: ScheduledMessage, key: SymmetricKey) -> ScheduledMessage {
        var j = job
        j.mac = mac(job, key: key)
        return j
    }

    public static func isValid(_ job: ScheduledMessage, key: SymmetricKey?) -> Bool {
        guard let key, let stored = job.mac, let given = Data(base64Encoded: stored) else { return false }
        return HMAC<SHA256>.isValidAuthenticationCode(given, authenticating: canonical(job), using: key)
    }

    public struct Checked: Sendable {
        /// Jobs that may stay in the queue (their mode made safe).
        public var jobs: [ScheduledMessage]
        /// Of those, the ones whose MAC is valid: only these run on their own.
        public var trusted: Set<UUID>
        /// Dropped jobs and why (for the log; ids only, never text).
        public var dropped: [(id: UUID, reason: String)]
    }

    /// Checks a freshly loaded queue. A job with a MAC that doesn't verify is dropped; a job with no
    /// MAC is kept but untrusted (it runs only after the user confirms it). Every job must also have
    /// UUID chat ids, an existing project folder and at most `maxTextLength` characters of text.
    public static func check(_ jobs: [ScheduledMessage], key: SymmetricKey?,
                             isDirectory: (String) -> Bool = QueueIntegrity.isDirectory) -> Checked {
        var out = Checked(jobs: [], trusted: [], dropped: [])
        for var j in jobs {
            if j.mac != nil, !isValid(j, key: key) { out.dropped.append((j.id, "its signature doesn't match")); continue }
            if let reason = problem(j, isDirectory: isDirectory) { out.dropped.append((j.id, reason)); continue }
            let trusted = j.mac != nil
            if j.code != nil {
                let safe = CodeCommand.safePermissionMode(j.code!.permissionMode)
                if safe != j.code!.permissionMode {
                    j.code!.permissionMode = safe
                    if trusted, let key { j = signed(j, key: key) }
                }
            }
            out.jobs.append(j)
            if trusted { out.trusted.insert(j.id) }
        }
        return out
    }

    /// Why a job can't be kept, or nil.
    public static func problem(_ j: ScheduledMessage, isDirectory: (String) -> Bool) -> String? {
        for id in [j.conversationId, j.createdConversationId].compactMap({ $0 }) where UUID(uuidString: id) == nil {
            return "its chat id isn't a UUID"
        }
        if j.text.count > maxTextLength { return "its text is longer than \(maxTextLength) characters" }
        if let c = j.code {
            if c.sessionId.map({ UUID(uuidString: $0) == nil }) ?? false { return "its Claude Code session id isn't a UUID" }
            guard c.projectPath.hasPrefix("/"), isDirectory(c.projectPath) else { return "its project folder doesn't exist" }
        }
        return nil
    }

    public static func isDirectory(_ path: String) -> Bool {
        var dir: ObjCBool = false
        return FileManager.default.fileExists(atPath: path, isDirectory: &dir) && dir.boolValue
    }

    /// Whether the queue should keep the Mac awake: a job this app signed is running, or waiting with
    /// a known time. An unsigned job can't run on its own, so it never counts.
    public static func keepsAwake(_ jobs: [ScheduledMessage], trusted: Set<UUID>) -> Bool {
        jobs.contains { $0.state.isActive && trusted.contains($0.id) && ($0.fireAt != nil || $0.state != .waiting) }
    }

    /// A new random 256-bit key.
    public static func newKey() -> SymmetricKey { SymmetricKey(size: .bits256) }
}
