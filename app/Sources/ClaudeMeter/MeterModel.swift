import Foundation
import MeterCore
import Observation

/// The data that the menu bar item, the dropdown, and the pinned window show.
/// `@Observable` makes SwiftUI redraw a view when a value it uses changes.
@Observable
final class MeterModel {
    private(set) var state: LimitsState = .missing
    private(set) var sessions: [Session] = []
    private(set) var now = Date().timeIntervalSince1970

    private let limitsReader: LimitsReader
    private let sessionsReader: SessionsReader

    init(stateFolder: URL) {
        limitsReader = LimitsReader(stateFolder: stateFolder)
        sessionsReader = SessionsReader(stateFolder: stateFolder)
        refresh()
    }

    /// Called every second. The files are tiny, and reading them each time
    /// is simpler than watching them, because the scripts replace the files.
    func refresh() {
        let newState = limitsReader.read()
        if newState != state { state = newState }
        let newSessions = sessionsReader.read()
        if newSessions != sessions { sessions = newSessions }
        now = Date().timeIntervalSince1970
    }

    /// The same folder the Python scripts use, with the same override for tests.
    static func defaultStateFolder() -> URL {
        if let path = ProcessInfo.processInfo.environment["CLAUDE_METER_STATE_DIR"] {
            return URL(fileURLWithPath: path)
        }
        return FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/ClaudeMeter")
    }
}
