import Foundation

public enum LiveLogSeverity: String, CaseIterable, Codable, Equatable, Hashable, Sendable {
    case debug = "DEBUG"
    case info = "INFO"
    case warn = "WARN"
    case error = "ERROR"

    public var rank: Int {
        switch self {
        case .debug: 0
        case .info: 1
        case .warn: 2
        case .error: 3
        }
    }
}

public struct LiveLogEntry: Identifiable, Codable, Equatable, Hashable, Sendable {
    public let id: UInt64
    public let timestamp: Date
    public let level: LiveLogSeverity
    public let module: String
    public let message: String

    public init(
        id: UInt64,
        timestamp: Date = .now,
        level: LiveLogSeverity,
        module: String,
        message: String
    ) {
        self.id = id
        self.timestamp = timestamp
        self.level = level
        self.module = module
        self.message = message
    }
}

/// Fixed-capacity O(1) ring buffer for live log streaming without unbounded
/// memory growth or main-actor allocations.
public struct LiveLogRingBuffer: Sendable {
    public static let defaultCapacity = 2_000

    public let capacity: Int
    private var storage: [LiveLogEntry?]
    private var head: Int = 0
    public private(set) var count: Int = 0
    private var nextID: UInt64 = 1

    public init(capacity: Int = defaultCapacity) {
        let clamped = max(1, capacity)
        self.capacity = clamped
        self.storage = Array(repeating: nil, count: clamped)
    }

    @discardableResult
    public mutating func append(
        timestamp: Date = .now,
        level: LiveLogSeverity,
        module: String,
        message: String
    ) -> LiveLogEntry {
        let entry = LiveLogEntry(
            id: nextID,
            timestamp: timestamp,
            level: level,
            module: module,
            message: message
        )
        nextID &+= 1
        append(entry)
        return entry
    }

    public mutating func append(_ entry: LiveLogEntry) {
        if count == capacity {
            storage[head] = entry
            head = (head + 1) % capacity
        } else {
            let tail = (head + count) % capacity
            storage[tail] = entry
            count += 1
        }
    }

    public func snapshot() -> [LiveLogEntry] {
        guard count > 0 else { return [] }
        var result: [LiveLogEntry] = []
        result.reserveCapacity(count)
        for offset in 0..<count {
            let index = (head + offset) % capacity
            if let entry = storage[index] {
                result.append(entry)
            }
        }
        return result
    }

    public func filtered(
        level: LiveLogSeverity?,
        module: String?,
        query: String
    ) -> [LiveLogEntry] {
        let trimmedModule = module?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let trimmedQuery = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return snapshot().filter { entry in
            if let level, entry.level != level {
                return false
            }
            if !trimmedModule.isEmpty,
               entry.module.caseInsensitiveCompare(trimmedModule) != .orderedSame {
                return false
            }
            if !trimmedQuery.isEmpty {
                let matchesMessage = entry.message.localizedCaseInsensitiveContains(trimmedQuery)
                let matchesModule = entry.module.localizedCaseInsensitiveContains(trimmedQuery)
                if !matchesMessage && !matchesModule {
                    return false
                }
            }
            return true
        }
    }

    public func distinctModules() -> [String] {
        var seen = Set<String>()
        var modules: [String] = []
        for entry in snapshot() {
            if seen.insert(entry.module).inserted {
                modules.append(entry.module)
            }
        }
        return modules.sorted()
    }

    public mutating func clear() {
        for idx in 0..<capacity {
            storage[idx] = nil
        }
        head = 0
        count = 0
    }

    public static func exportText(entries: [LiveLogEntry]) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return entries.map { entry in
            "\(formatter.string(from: entry.timestamp)) [\(entry.level.rawValue)] [\(entry.module)] \(entry.message)"
        }.joined(separator: "\n")
    }
}

public enum LiveLogParser {
    public static func parseLine(
        _ rawLine: String,
        defaultModule: String = "app",
        id: UInt64 = 0,
        fallbackTimestamp: Date = .now
    ) -> LiveLogEntry? {
        let trimmed = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        var remaining = trimmed
        var timestamp = fallbackTimestamp

        // Optional leading ISO-8601 timestamp token
        if let firstSpace = remaining.firstIndex(of: " ") {
            let token = String(remaining[..<firstSpace])
            if let parsedDate = parseISO8601(token) {
                timestamp = parsedDate
                remaining = String(remaining[remaining.index(after: firstSpace)...])
                    .trimmingCharacters(in: .whitespaces)
            }
        }

        // Optional [LEVEL] or level=...
        var detectedLevel: LiveLogSeverity?
        let levelPrefixes: [(String, LiveLogSeverity)] = [
            ("[ERROR]", .error),
            ("[ERR]", .error),
            ("[WARN]", .warn),
            ("[WARNING]", .warn),
            ("[INFO]", .info),
            ("[DEBUG]", .debug),
            ("ERROR:", .error),
            ("WARN:", .warn),
            ("INFO:", .info),
            ("DEBUG:", .debug),
        ]
        let upperRemaining = remaining.uppercased()
        for (prefix, severity) in levelPrefixes {
            if upperRemaining.hasPrefix(prefix) {
                detectedLevel = severity
                remaining = String(remaining.dropFirst(prefix.count))
                    .trimmingCharacters(in: .whitespaces)
                break
            }
        }

        // Optional [module] tag
        var module = defaultModule
        if remaining.hasPrefix("["),
           let closing = remaining.firstIndex(of: "]"),
           closing > remaining.index(after: remaining.startIndex) {
            let extracted = String(remaining[remaining.index(after: remaining.startIndex)..<closing])
                .trimmingCharacters(in: .whitespaces)
            if !extracted.isEmpty && extracted.count <= 48 {
                module = extracted
                remaining = String(remaining[remaining.index(after: closing)...])
                    .trimmingCharacters(in: .whitespaces)
            }
        }

        let level = detectedLevel ?? inferSeverity(from: remaining)
        return LiveLogEntry(
            id: id,
            timestamp: timestamp,
            level: level,
            module: module,
            message: remaining
        )
    }

    private static func inferSeverity(from text: String) -> LiveLogSeverity {
        let lower = text.lowercased()
        if lower.contains("failed") || lower.contains("error=") || lower.contains("fatal") || lower.contains("failure") {
            return .error
        }
        if lower.contains("warn") || lower.contains("timeout") || lower.contains("retry") || lower.contains("stalled") {
            return .warn
        }
        if lower.contains("verbose") || lower.contains("debug") || lower.contains("stage=providermessage hostsend") {
            return .debug
        }
        return .info
    }

    private static func parseISO8601(_ token: String) -> Date? {
        guard token.count >= 19, token.contains("T") else { return nil }
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let d = formatter.date(from: token) { return d }
        formatter.formatOptions = [.withInternetDateTime]
        return formatter.date(from: token)
    }
}
