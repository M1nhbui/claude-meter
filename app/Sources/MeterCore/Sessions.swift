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
    static let hiddenSeconds: Double = 12 * 60 * 60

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

    /// A crashed session never reports its end. The app does not delete files,
    /// so it hides sessions that have been silent for very long.
    public func isHidden(now: Double) -> Bool {
        now - lastEventAt > Session.hiddenSeconds
    }

    public func statusText(now: Double) -> String {
        isInactive(now: now) ? "Inactive" : status.label
    }

    /// Working time of the current turn, or time since the last event.
    public func timeText(now: Double) -> String {
        if status == .working && !isInactive(now: now) { return formatDuration(now - turnStartedAt) }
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

/// Sessions for the dropdown: Needs you, Done, Working, Stopped, Inactive.
/// The most recent event comes first between equals.
public func sessionsByUrgency(_ sessions: [Session], now: Double) -> [Session] {
    func rank(_ session: Session) -> Int {
        if session.isInactive(now: now) { return 4 }
        switch session.status {
        case .needsYou: return 0
        case .done: return 1
        case .working: return 2
        case .stopped: return 3
        }
    }
    return sessions
        .filter { !$0.isHidden(now: now) }
        // Compares the ranks first, then the times.
        .sorted { (rank($0), -$0.lastEventAt) < (rank($1), -$1.lastEventAt) }
}

/// Picks the one session for the pinned window. Stopped and inactive sessions
/// do not need attention. A finished one does, but only for a while.
public func mostUrgentSession(_ sessions: [Session], now: Double) -> Session? {
    sessionsByUrgency(sessions, now: now).first { session in
        switch session.status {
        case .needsYou: return true
        case .done: return now - session.lastEventAt <= Session.inactiveSeconds
        case .working: return !session.isInactive(now: now)
        case .stopped: return false
        }
    }
}
