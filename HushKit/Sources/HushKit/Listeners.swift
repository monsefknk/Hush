import Foundation

/// A process that's reading from a microphone right now.
public struct Listener: Sendable, Equatable, Identifiable {
    public var id: String { appPath ?? bundleID ?? "pid \(pid)" }
    public var pid: Int32
    public var bundleID: String?
    /// The outermost `.app` bundle the process belongs to, if any.
    public var appPath: String?
    public var name: String

    public init(pid: Int32, bundleID: String?, appPath: String?, name: String) {
        self.pid = pid
        self.bundleID = bundleID
        self.appPath = appPath
        self.name = name
    }
}

public enum Listeners {
    /// The outermost app bundle in an executable path. Browser and Electron helpers live deep inside
    /// their app ("…/Google Chrome.app/…/Google Chrome Helper.app/…"), and the user knows the outer one.
    public static func appBundle(forExecutable path: String) -> String? {
        guard let r = path.range(of: ".app/") ?? (path.hasSuffix(".app") ? path.range(of: ".app", options: .backwards) : nil)
        else { return nil }
        return String(path[..<r.lowerBound]) + ".app"
    }

    /// "Google Chrome.app" → "Google Chrome".
    public static func displayName(appPath: String) -> String {
        let last = appPath.split(separator: "/").last.map(String.init) ?? appPath
        return last.hasSuffix(".app") ? String(last.dropLast(4)) : last
    }

    /// Merges helpers of the same app into one row and drops Hush itself. Sorted by name.
    public static func merge(_ list: [Listener], excludingBundleID own: String?) -> [Listener] {
        var seen: [String: Listener] = [:]
        for l in list where l.bundleID == nil || l.bundleID != own {
            if seen[l.id] == nil { seen[l.id] = l }
        }
        return seen.values.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    public static func sentence(_ list: [Listener], muted: Bool) -> String {
        let names = list.map(\.name)
        let who: String
        switch names.count {
        case 0: return muted ? "Muted. No app is using the microphone." : "No app is using the microphone."
        case 1: who = names[0]
        case 2: who = "\(names[0]) and \(names[1])"
        default: who = "\(names[0]), \(names[1]) and \(names.count - 2) more"
        }
        let verb = names.count == 1 ? "is" : "are"
        return muted ? "\(who) \(verb) listening, but hear\(names.count == 1 ? "s" : "") only silence."
                     : "\(who) \(verb) listening to you."
    }
}
