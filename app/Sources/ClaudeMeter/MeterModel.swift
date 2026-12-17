import Foundation
import MeterCore
import Observation

/// The data that the menu bar item and the dropdown show.
/// `@Observable` makes SwiftUI redraw a view when a value it uses changes.
@Observable
final class MeterModel {
    private(set) var state: LimitsState = .missing
    private(set) var now = Date().timeIntervalSince1970

    private let reader: LimitsReader

    init(stateFolder: URL) {
        reader = LimitsReader(stateFolder: stateFolder)
        refresh()
    }

    /// Called every second. The file is tiny, and reading it each time is
    /// simpler than watching it, because the script replaces the file.
    func refresh() {
        let newState = reader.read()
        if newState != state { state = newState }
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
