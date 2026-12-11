import Foundation
import os

/// SDK günlüğü (os_log, alt sistem "com.birebirsoft.kus"). Seviye `Kus.logLevel` ile değişir.
public enum KusLogLevel: Int, Comparable {
    case none = 0, error, warn, info, debug, verbose

    public static func < (lhs: KusLogLevel, rhs: KusLogLevel) -> Bool { lhs.rawValue < rhs.rawValue }
}

enum Logger {
    static var level: KusLogLevel = .warn
    private static let log = OSLog(subsystem: "com.birebirsoft.kus", category: "Kus")

    private static func write(_ wanted: KusLogLevel, _ type: OSLogType, _ message: String) {
        guard wanted <= level else { return }
        os_log("%{public}@", log: log, type: type, message)
    }

    static func debug(_ message: String) { write(.debug, .debug, message) }

    static func warn(_ message: String) { write(.warn, .default, message) }

    static func error(_ message: String) { write(.error, .error, message) }
}
