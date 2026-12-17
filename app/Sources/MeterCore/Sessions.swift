import Foundation

public enum SessionStatus: String, Decodable {
    case working
    case needsYou = "needs_you"
    case done
    case stopped

    public var label: String {
        switch self {
        case .working: return "Working"
        case .needsYou: return "Needs you"
        case .done: return "Done"
        case .stopped: return "Stopped"
        }
    }
}

/// One Claude Code session, as saved by the hook script.
public struct Session: Decodable, Equatable {
    static let inactiveSeconds: Double = 15 * 60

    public let id: String
    public let project: String
    public let status: SessionStatus
    public let turnStartedAt: Double
    public let lastEventAt: Double

    enum CodingKeys: String, CodingKey {
        case id = "session_id"
        case project
        case status
        case turnStartedAt = "turn_started_at"
        case lastEventAt = "last_event_at"
    }

    public init(id: String, project: String, status: SessionStatus,
                turnStartedAt: Double, lastEventAt: Double) {
        self.id = id
        self.project = project
        self.status = status
        self.turnStartedAt = turnStartedAt
        self.lastEventAt = lastEventAt
    }

    /// A working session with no news for a while has probably been closed.
    public func isInactive(now: Double) -> Bool {
        status == .working && now - lastEventAt > Session.inactiveSeconds
    }

    /// Working time of the current turn, or time since the last event.
    public func timeText(now: Double) -> String {
        if status == .working { return formatDuration(now - turnStartedAt) }
        return formatDuration(now - lastEventAt) + " ago"
    }
}

/// Reads the session files. Like `LimitsReader`, it never writes.
public struct SessionsReader {
    let folder: URL

    public init(stateFolder: URL) {
        folder = stateFolder.appendingPathComponent("sessions")
    }

    public func read() -> [Session] {
        let files = try? FileManager.default.contentsOfDirectory(
            at: folder, includingPropertiesForKeys: nil
        )
        let sessions = (files ?? [])
            .filter { $0.pathExtension == "json" }
            // Skips a file that is damaged or was just removed.
            .compactMap { try? JSONDecoder().decode(Session.self, from: Data(contentsOf: $0)) }
        // Folder order is not fixed, so sort to get the same list each time.
        return sessions.sorted { $0.id < $1.id }
    }
}

/// Picks the one session for the pinned window: Needs you, then Done, then
/// Working. The most recent event decides between equals.
public func mostUrgentSession(_ sessions: [Session], now: Double) -> Session? {
    let order: [SessionStatus] = [.needsYou, .done, .working]
    for status in order {
        let matches = sessions.filter { $0.status == status && !$0.isInactive(now: now) }
        if let newest = matches.max(by: { $0.lastEventAt < $1.lastEventAt }) {
            return newest
        }
    }
    return nil
}
