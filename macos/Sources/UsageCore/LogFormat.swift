import Foundation

/// What may appear in the debug log (and, unless the user opts in, in notifications) about a
/// scheduled message: ids, project names and lengths. Never the message text, a chat or session
/// title (claude.ai and Claude Code derive those from the messages), replies, CLI output or
/// claude.ai error bodies.
public enum LogFormat {
    /// Message-derived text as its length only.
    public static func redact(_ s: String) -> String { "[\(s.count) chars]" }
    public static func redact<S: StringProtocol>(_ s: S) -> String { "[\(s.count) chars]" }

    /// "job 1a2b3c4d (Claude Code in my-app, 120 chars)" / "job 1a2b3c4d (claude.ai chat 9f8e7d6c, 42 chars)".
    public static func job(_ j: ScheduledMessage) -> String {
        "job \(j.id.uuidString.prefix(8).lowercased()) (\(destination(j)), \(j.text.count) chars)"
    }

    /// Where a job goes, without any title: "Claude Code in my-app", "claude.ai chat 9f8e7d6c" or "a new claude.ai chat".
    public static func destination(_ j: ScheduledMessage) -> String {
        if let c = j.code { return "Claude Code in \(c.projectName)" }
        return j.targetConversation.map { "claude.ai chat \($0.prefix(8))" } ?? "a new claude.ai chat"
    }

    /// An error for the log: claude.ai response bodies are left out.
    public static func error(_ e: Error) -> String {
        if let api = e as? ClaudeAPIError { return api.logDescription }
        return String(describing: e)
    }

    public enum Outcome: Sendable { case finished, replied, failed }

    /// Notification for a finished/failed job. With `showPreview` off (the default) the title and
    /// body are generic; on, they include the chat name and the start of the reply or error.
    public static func notification(_ j: ScheduledMessage, _ outcome: Outcome, preview: String?, showPreview: Bool) -> (title: String, body: String) {
        let p = preview?.trimmingCharacters(in: .whitespacesAndNewlines).prefix(140).description ?? ""
        switch outcome {
        case .finished:
            let project = j.code?.projectName ?? "Claude Code"
            return ("Claude Code finished in \(project)", showPreview && !p.isEmpty ? p : "Your scheduled message was run.")
        case .replied:
            return (showPreview ? "Claude replied in \(j.conversationName)" : "Claude replied",
                    showPreview && !p.isEmpty ? p : "Your scheduled message was sent and answered.")
        case .failed:
            return ("Scheduled message not sent",
                    showPreview ? "\(j.conversationName): \(p)" : "\(destination(j)): open the Schedule tab for details.")
        }
    }
}

extension ClaudeAPIError {
    /// `description` without the response snippet.
    public var logDescription: String {
        switch self {
        case .http(let s, let snip): return "HTTP \(s) (\(snip.count)-char body not logged)"
        case .invalidJSON(let snip): return "Response wasn't JSON (\(snip.count)-char body not logged)"
        default: return description
        }
    }
}
