import Foundation

/// Whether another running process is a second copy of this app (F12). A process only counts when
/// its bundle identifier and its bundle path both match this app's, so another program that merely
/// names its executable "ClaudeUsageBar" can't make the app quit at launch. A bare dev build (no
/// bundle identifier) matches only the same executable path.
public enum SingleInstance {
    public struct Process: Sendable, Equatable {
        public var pid: Int32
        public var bundleIdentifier: String?
        public var bundlePath: String?
        public var executablePath: String?
        public init(pid: Int32, bundleIdentifier: String?, bundlePath: String?, executablePath: String?) {
            self.pid = pid; self.bundleIdentifier = bundleIdentifier; self.bundlePath = bundlePath; self.executablePath = executablePath
        }
    }

    public static func isDuplicate(_ other: Process, of me: Process) -> Bool {
        guard other.pid != me.pid else { return false }
        if let id = me.bundleIdentifier {
            return other.bundleIdentifier == id && standardized(other.bundlePath) == standardized(me.bundlePath) && me.bundlePath != nil
        }
        return other.bundleIdentifier == nil && me.executablePath != nil && standardized(other.executablePath) == standardized(me.executablePath)
    }

    static func standardized(_ p: String?) -> String? {
        p.map { URL(fileURLWithPath: $0).resolvingSymlinksInPath().standardizedFileURL.path }
    }
}
