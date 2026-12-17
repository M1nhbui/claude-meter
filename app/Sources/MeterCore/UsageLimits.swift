import Foundation

/// One limit window, as saved by the status line script.
/// `Codable` types can be read straight from JSON. This one only needs to be
/// read, so it is `Decodable`.
public struct LimitWindow: Decodable, Equatable {
    public let usedPercentage: Double
    public let resetsAt: Double
    public let updatedAt: Double

    // Maps the Swift names to the names in the JSON file.
    enum CodingKeys: String, CodingKey {
        case usedPercentage = "used_percentage"
        case resetsAt = "resets_at"
        case updatedAt = "updated_at"
    }

    public init(usedPercentage: Double, resetsAt: Double, updatedAt: Double) {
        self.usedPercentage = usedPercentage
        self.resetsAt = resetsAt
        self.updatedAt = updatedAt
    }

    /// The percentage as shown to the user. Colors use it too, so they always
    /// agree with the visible number.
    public var shownPercentage: Int { Int(usedPercentage.rounded()) }

    public func hasReset(now: Double) -> Bool { resetsAt <= now }

    public func isOld(now: Double) -> Bool {
        now - updatedAt > UsageLimits.oldDataSeconds
    }
}

public struct UsageLimits: Decodable, Equatable {
    public static let oldDataSeconds: Double = 15 * 60

    // A `?` type can be nil, which here means "not in the file".
    public let fiveHour: LimitWindow?
    public let sevenDay: LimitWindow?

    enum CodingKeys: String, CodingKey {
        case fiveHour = "five_hour"
        case sevenDay = "seven_day"
    }

    public init(fiveHour: LimitWindow?, sevenDay: LimitWindow?) {
        self.fiveHour = fiveHour
        self.sevenDay = sevenDay
    }

    /// Time of the newest update, or nil if there are no windows.
    public var lastUpdate: Double? {
        [fiveHour, sevenDay].compactMap { $0?.updatedAt }.max()
    }
}

/// The three possible results of reading limits.json.
public enum LimitsState: Equatable {
    case missing
    case unreadable
    case loaded(UsageLimits)
}

/// Reads limits.json. This app never writes to the state folder.
public struct LimitsReader {
    public let fileURL: URL

    public init(stateFolder: URL) {
        fileURL = stateFolder.appendingPathComponent("limits.json")
    }

    public func read() -> LimitsState {
        guard FileManager.default.fileExists(atPath: fileURL.path) else {
            return .missing
        }
        // `try?` turns an error into nil.
        guard let data = try? Data(contentsOf: fileURL),
              let limits = try? JSONDecoder().decode(UsageLimits.self, from: data)
        else {
            return .unreadable
        }
        return limits.lastUpdate == nil ? .missing : .loaded(limits)
    }
}
