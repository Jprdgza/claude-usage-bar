import Foundation

import CryptoKit

/// Where the app may talk and with which credentials. Compiled in and never read from a file: an
/// edited endpoints.json must not be able to send the session cookie or API key anywhere else.
public enum Pinned {
    public static let baseURL = "https://claude.ai"
    public static let allowedHosts = ["claude.ai", "api.anthropic.com"]
    public static let sessionCookie = "sessionKey"
    public static let orgCookie = "lastActiveOrg"
    public static let cookieDomain = "claude.ai"
    public static let countTokensURL = "https://api.anthropic.com/v1/messages/count_tokens"
    public static let loginPath = "/login"
    public static let webTransportOriginPath = "/robots.txt"
}

/// Everything that is "claude.ai's current shape" rather than logic lives here: endpoint paths,
/// window labels, and every estimation constant. The default is compiled in (`DefaultConfig.json`).
/// A user copy at `~/Library/Application Support/ClaudeUsageBar/endpoints.json` can change the
/// estimation constants, model tables, window labels, peak hours, scheduling timing and the
/// relative `/api/...` paths (see `ConfigOverride`); hosts, cookies and credentials stay `Pinned`.
public struct AppConfig: Codable, Sendable {
    public var configVersion: Int
    public var endpoints: Endpoints
    public var baseURL: String { Pinned.baseURL }
    public var allowedHosts: [String] { Pinned.allowedHosts }
    public var cookies: Cookies { Cookies(session: Pinned.sessionCookie, org: Pinned.orgCookie, domain: Pinned.cookieDomain) }
    public var webTransportOriginPath: String { Pinned.webTransportOriginPath }
    public var tokens: TokenConstants
    public var modelFamilies: [String]
    public var modelWeights: [String: ModelWeight]
    public var familyWeights: [String: Double]
    public var fallbackWeight: Double
    public var contextWindows: [String: ContextWindow]
    public var estimatedCaps: [String: [String: Double]]
    public var peakHours: PeakHours
    public var windowKinds: [String: WindowKind]
    public var legacyWindowKeys: [String: LegacyWindow]
    public var sandboxTools: [String]
    public var visualizeToolId: String
    public var countTokensModel: String
    /// Timing for scheduled messages (all targets). Optional so older override files still load.
    public var scheduling: SchedulingConfig?
    public var schedule: SchedulingConfig { scheduling ?? SchedulingConfig() }

    public struct SchedulingConfig: Codable, Sendable {
        /// Wait this long after the reset time before sending (lets the counters roll over).
        public var delayAfterResetSeconds: Double = 60
        /// If the limit is still hit, retry every `limitRetrySeconds` for this long.
        public var limitRetryMinutes: Double = 30
        public var limitRetrySeconds: Double = 120
        public init() {}
    }

    public struct Endpoints: Codable, Sendable {
        public var usage: String
        public var credits: String
        public var bootstrap: String
        public var accountProfile: String
        public var organizations: String
        public var conversationList: String
        public var conversationTree: String
        public var projectStats: String
        public var login: String { Pinned.loginPath }
        public var anthropicCountTokens: String { Pinned.countTokensURL }

        /// The paths an override may change, by JSON key.
        static let overridable: [String: WritableKeyPath<Endpoints, String>] = [
            "usage": \.usage, "credits": \.credits, "bootstrap": \.bootstrap, "accountProfile": \.accountProfile,
            "organizations": \.organizations, "conversationList": \.conversationList,
            "conversationTree": \.conversationTree, "projectStats": \.projectStats,
        ]
    }

    public struct Cookies: Codable, Sendable {
        public var session: String
        public var org: String
        public var domain: String
    }

    public struct TokenConstants: Codable, Sendable {
        public var systemPrompt: [String: Int]
        public var preferencesSection: Int
        public var featurePrompts: [String: Int]
        public var compactionSummary: Int
        public var outputMultiplier: Double
        public var cachingMultiplier: Double
        public var cacheLifetimeMinutes: Double
        public var localEstimatorMultiplier: Double
        public var workspaceAttachmentMaxTokens: Int
        public var imageTokensPerPixelDivisor: Double
        public var imageTokensMax: Int
        public var documentTokensPerPage: Int
    }

    public struct ContextWindow: Codable, Sendable {
        public var chat: Int
        public var workspace: [Int]
    }

    public struct PeakHours: Codable, Sendable {
        public var weekdaysOnly: Bool
        public var startHourUTC: Int
        public var endHourUTC: Int
        public var sessionCapDivisor: Double
    }

    public struct WindowKind: Codable, Sendable {
        public var label: String
        public var hours: Double?
        public var capKey: String?
    }

    public struct LegacyWindow: Codable, Sendable {
        public var kind: String
        public var model: String?
    }

    public var cacheLifetime: TimeInterval { tokens.cacheLifetimeMinutes * 60 }
    public var fixedSystemPromptTokens: Int { tokens.systemPrompt.values.reduce(0, +) }

    public func url(_ template: String, _ params: [String: String] = [:]) -> URL? {
        var path = template
        for (k, v) in params {
            let escaped = v.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? v
            path = path.replacingOccurrences(of: "{\(k)}", with: escaped)
        }
        if path.hasPrefix("http://") || path.hasPrefix("https://") { return URL(string: path) }
        guard path.hasPrefix("/"), !path.hasPrefix("//") else { return nil }
        return URL(string: Pinned.baseURL + path)
    }
}

/// A model's cost weight: a flat number, or tiered by conversation length.
public enum ModelWeight: Codable, Sendable, Equatable {
    case flat(Double)
    case tiered(weight: Double, longWeight: Double, longAbove: Int)

    private struct Tiered: Codable { var weight: Double; var longWeight: Double; var longAbove: Int }

    public init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if let n = try? c.decode(Double.self) { self = .flat(n); return }
        let t = try c.decode(Tiered.self)
        self = .tiered(weight: t.weight, longWeight: t.longWeight, longAbove: t.longAbove)
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        switch self {
        case .flat(let n): try c.encode(n)
        case .tiered(let w, let lw, let la): try c.encode(Tiered(weight: w, longWeight: lw, longAbove: la))
        }
    }

    public func value(forLength length: Int) -> Double {
        switch self {
        case .flat(let n): return n
        case .tiered(let w, let lw, let la): return length > la ? lw : w
        }
    }
}

/// The compiled-in default, exported so the app can write a copy users can edit.
public enum DefaultConfigExport {
    public static var json: String { DefaultConfig.json }
}

/// What endpoints.json may change. Anything else in the file (baseURL, allowedHosts, cookies,
/// login, count_tokens URL, sending, ...) is ignored.
public struct ConfigOverride: Decodable, Sendable {
    public var endpoints: [String: String]?
    public var tokens: AppConfig.TokenConstants?
    public var modelFamilies: [String]?
    public var modelWeights: [String: ModelWeight]?
    public var familyWeights: [String: Double]?
    public var fallbackWeight: Double?
    public var contextWindows: [String: AppConfig.ContextWindow]?
    public var estimatedCaps: [String: [String: Double]]?
    public var peakHours: AppConfig.PeakHours?
    public var windowKinds: [String: AppConfig.WindowKind]?
    public var legacyWindowKeys: [String: AppConfig.LegacyWindow]?
    public var sandboxTools: [String]?
    public var visualizeToolId: String?
    public var countTokensModel: String?
    public var scheduling: AppConfig.SchedulingConfig?

    /// Keys that used to be overridable and no longer are, so the log can say they were ignored.
    public static let pinnedKeys = ["baseURL", "allowedHosts", "cookies", "webTransportOriginPath", "sending"]
    /// Endpoint keys that are compiled in; older copies of the default still contain them, so they
    /// are ignored (and logged) rather than rejecting the file.
    public static let pinnedEndpointKeys: Set<String> = ["login", "anthropicCountTokens"]

    /// A relative claude.ai API path: no scheme, no host, no `//`, no `@`.
    public static func isSafePath(_ p: String) -> Bool {
        guard !p.contains("//"), !p.contains("@"), !p.contains(":") else { return false }
        return p.range(of: #"^/api/[A-Za-z0-9_{}/.?=&-]*$"#, options: .regularExpression) != nil
    }

    public enum Rejection: Error, CustomStringConvertible {
        case unsafePath(key: String, value: String)
        case unknownEndpoint(String)
        public var description: String {
            switch self {
            case .unsafePath(let k, let v): return "endpoints.\(k) = \"\(v)\" is not a relative /api/ path"
            case .unknownEndpoint(let k): return "endpoints.\(k) can't be overridden (only \(AppConfig.Endpoints.overridable.keys.sorted().joined(separator: ", ")))"
            }
        }
    }

    /// The built-in config with this override applied. Throws (rejecting the whole override) on any
    /// endpoint that isn't a known key with a safe relative path.
    public func applied(to base: AppConfig) throws -> AppConfig {
        var c = base
        for (k, v) in endpoints ?? [:] where !Self.pinnedEndpointKeys.contains(k) {
            guard let kp = AppConfig.Endpoints.overridable[k] else { throw Rejection.unknownEndpoint(k) }
            guard Self.isSafePath(v) else { throw Rejection.unsafePath(key: k, value: v) }
            c.endpoints[keyPath: kp] = v
        }
        if let v = tokens { c.tokens = v }
        if let v = modelFamilies { c.modelFamilies = v }
        if let v = modelWeights { c.modelWeights = v }
        if let v = familyWeights { c.familyWeights = v }
        if let v = fallbackWeight { c.fallbackWeight = v }
        if let v = contextWindows { c.contextWindows = v }
        if let v = estimatedCaps { c.estimatedCaps = v }
        if let v = peakHours { c.peakHours = v }
        if let v = windowKinds { c.windowKinds = v }
        if let v = legacyWindowKeys { c.legacyWindowKeys = v }
        if let v = sandboxTools { c.sandboxTools = v }
        if let v = visualizeToolId { c.visualizeToolId = v }
        if let v = countTokensModel { c.countTokensModel = v }
        if let v = scheduling { c.scheduling = v }
        return c
    }
}

public enum ConfigLoader {
    public static func defaultConfig() -> AppConfig {
        // The compiled-in default is covered by a unit test, so this cannot fail in a shipped build.
        try! JSONDecoder().decode(AppConfig.self, from: Data(DefaultConfig.json.utf8))
    }

    public struct Loaded: Sendable {
        public var config: AppConfig
        /// Why the override (or part of it) was ignored, for the log and Settings.
        public var problem: String?
        /// SHA-256 (hex) of the override file when it is in use.
        public var overrideSHA256: String?
    }

    /// The built-in config with endpoints.json applied when it exists and passes the checks.
    public static func load(overrideURL: URL?) -> Loaded {
        guard let url = overrideURL, FileManager.default.fileExists(atPath: url.path) else {
            return Loaded(config: defaultConfig())
        }
        do {
            let data = try Data(contentsOf: url)
            return try load(overrideData: data, name: url.lastPathComponent)
        } catch {
            return Loaded(config: defaultConfig(), problem: "Ignored \(url.lastPathComponent): \(error)")
        }
    }

    public static func load(overrideData data: Data, name: String = "endpoints.json") throws -> Loaded {
        let override = try JSONDecoder().decode(ConfigOverride.self, from: data)
        let config = try override.applied(to: defaultConfig())
        let raw = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:]
        var ignored = ConfigOverride.pinnedKeys.filter { raw[$0] != nil }
        if let ep = raw["endpoints"] as? [String: Any] { ignored += ConfigOverride.pinnedEndpointKeys.sorted().filter { ep[$0] != nil }.map { "endpoints.\($0)" } }
        let hash = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
        return Loaded(config: config,
                      problem: ignored.isEmpty ? nil : "\(name): ignored \(ignored.joined(separator: ", ")) (fixed in the app)",
                      overrideSHA256: hash)
    }
}
