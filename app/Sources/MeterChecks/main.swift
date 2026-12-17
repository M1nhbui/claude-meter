// A small test program. It exits with 1 if any check fails.
import Foundation
import MeterCore

var checkCount = 0
var failureCount = 0

func check<Value: Equatable>(_ name: String, _ actual: Value, _ expected: Value) {
    checkCount += 1
    if actual == expected {
        print("ok    \(name)")
    } else {
        failureCount += 1
        print("FAIL  \(name): got \(actual), expected \(expected)")
    }
}

let now: Double = 1_800_000_000
let minute: Double = 60
let hour: Double = 3_600

/// Makes a fresh window that resets after the given number of seconds.
func window(_ used: Double, resetsIn: Double, age: Double = 0) -> LimitWindow {
    LimitWindow(usedPercentage: used, resetsAt: now + resetsIn, updatedAt: now - age)
}

func forecast(_ used: Double, resetsIn: Double, age: Double = 0) -> PaceForecast? {
    PaceForecast.make(for: window(used, resetsIn: resetsIn, age: age), now: now)
}

func loaded(_ fiveHour: LimitWindow?, _ sevenDay: LimitWindow? = nil) -> LimitsState {
    .loaded(UsageLimits(fiveHour: fiveHour, sevenDay: sevenDay))
}

func checkCountdown() {
    check("countdown: hours and minutes", formatDuration(hour + 48 * minute + 59), "1h 48m")
    check("countdown: days", formatDuration(51 * hour), "2d 3h")
    check("countdown: just under an hour", formatDuration(hour - 1), "59m")
    check("countdown: minutes", formatDuration(minute), "1m")
    check("countdown: seconds", formatDuration(59.9), "59s")
    check("countdown: past", formatDuration(-5), "0s")
    check("countdown: with seconds", formatDuration(hour + 125, showSeconds: true), "1h 2m 5s")
    check("countdown: days skip seconds", formatDuration(25 * hour, showSeconds: true), "1d 1h")
    let target = window(50, resetsIn: 10)
    check("countdown: ticks", formatDuration(target.resetsAt - (now + 1)), "9s")
}

func checkForecast() {
    // 50% used in 2h means the other 50% takes 2h. The reset is 3h away.
    check("forecast: too fast", forecast(50, resetsIn: 3 * hour),
          .reachesLimit(inSeconds: 2 * hour))
    // 40% used in 4h means 6h more. The reset is 1h away.
    check("forecast: lasts", forecast(40, resetsIn: hour), .lastsUntilReset)
    // Exactly even pace is not a warning.
    check("forecast: even pace", forecast(50, resetsIn: 2.5 * hour), .lastsUntilReset)
    check("forecast: first 10 minutes", forecast(50, resetsIn: 5 * hour - 599), nil)
    check("forecast: at 10 minutes", forecast(50, resetsIn: 5 * hour - 600),
          .reachesLimit(inSeconds: 600))
    check("forecast: below 3%", forecast(2.9, resetsIn: hour), nil)
    check("forecast: at 3%", forecast(3, resetsIn: hour), .lastsUntilReset)
    check("forecast: 0% does not divide by zero", forecast(0, resetsIn: hour), nil)
    check("forecast: reset has passed", forecast(50, resetsIn: 0), nil)
    check("forecast: more than 5h to reset", forecast(50, resetsIn: 6 * hour), nil)
    check("forecast: 100%", forecast(100, resetsIn: hour), .limitReached)
    check("forecast: 100% early", forecast(100, resetsIn: 5 * hour - 60), .limitReached)
    check("forecast: old data", forecast(50, resetsIn: 3 * hour, age: 901), nil)
    check("forecast: text", forecastText(.reachesLimit(inSeconds: 2 * hour)),
          "At this pace, you reach the limit in 2h 0m")
    check("forecast: no text", forecastText(nil), nil)
}

func checkMenuBar() {
    check("level: 69", UsageLevel(percentage: 69), .normal)
    check("level: 70", UsageLevel(percentage: 70), .warning)
    check("level: 89", UsageLevel(percentage: 89), .warning)
    check("level: 90", UsageLevel(percentage: 90), .critical)

    let resetsIn = hour + 48 * minute
    check("menu bar: normal",
          MenuBarSummary(state: loaded(window(71, resetsIn: resetsIn)), now: now),
          MenuBarSummary(text: "71% · 1h 48m", fraction: 0.71, level: .warning))
    check("menu bar: color matches the rounded number",
          MenuBarSummary(state: loaded(window(69.6, resetsIn: hour)), now: now).level, .warning)
    check("menu bar: old data is gray",
          MenuBarSummary(state: loaded(window(71, resetsIn: hour, age: 901)), now: now).level, nil)
    check("menu bar: after reset",
          MenuBarSummary(state: loaded(window(71, resetsIn: 0)), now: now).text, "Reset")
    check("menu bar: missing", MenuBarSummary(state: .missing, now: now).text, "No data")
    check("menu bar: only weekly",
          MenuBarSummary(state: loaded(nil, window(5, resetsIn: hour)), now: now).text, "No data")
}

func checkMessages() {
    let fresh = loaded(window(5, resetsIn: hour, age: 900))
    check("message: 15 minutes is still fine", statusMessage(state: fresh, now: now), nil)
    let old = loaded(window(5, resetsIn: hour, age: 20 * minute))
    check("message: old", statusMessage(state: old, now: now),
          "This data is 20m old. It updates when you use Claude Code.")
    check("message: missing", statusMessage(state: .missing, now: now) != nil, true)
    check("message: damaged", statusMessage(state: .unreadable, now: now) != nil, true)
    let oneOld = loaded(window(5, resetsIn: hour, age: hour), window(5, resetsIn: hour))
    check("message: newest update counts", statusMessage(state: oneOld, now: now), nil)
}

func checkReader() throws {
    let files = FileManager.default
    let folder = files.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    // `defer` runs when the function ends, even after an error.
    defer { try? files.removeItem(at: folder) }
    let reader = LimitsReader(stateFolder: folder)

    check("reader: missing file", reader.read(), .missing)
    check("reader: does not create the folder", files.fileExists(atPath: folder.path), false)

    try files.createDirectory(at: folder, withIntermediateDirectories: true)
    func read(_ text: String) throws -> LimitsState {
        try text.write(to: reader.fileURL, atomically: true, encoding: .utf8)
        return reader.read()
    }
    check("reader: damaged file", try read("{broken"), .unreadable)
    check("reader: empty object", try read("{}"), .missing)

    let text = """
    {"five_hour": {"used_percentage": 71.4, "resets_at": 1800003600, "updated_at": 1800000000},
     "seven_day": {"used_percentage": 41, "resets_at": 1800090000, "updated_at": 1800000000}}
    """
    let expected = UsageLimits(
        fiveHour: LimitWindow(usedPercentage: 71.4, resetsAt: 1_800_003_600, updatedAt: now),
        sevenDay: LimitWindow(usedPercentage: 41, resetsAt: 1_800_090_000, updatedAt: now)
    )
    check("reader: both windows", try read(text), .loaded(expected))
    check("reader: leaves the file alone",
          try String(contentsOf: reader.fileURL, encoding: .utf8), text)

    let weeklyOnly = """
    {"seven_day": {"used_percentage": 41, "resets_at": 1800090000, "updated_at": 1800000000}}
    """
    check("reader: one window", try read(weeklyOnly),
          .loaded(UsageLimits(fiveHour: nil, sevenDay: expected.sevenDay)))
}

func checkSessions() throws {
    func session(_ id: String, _ status: SessionStatus, age: Double) -> Session {
        Session(id: id, project: "p", status: status,
                turnStartedAt: now - age - 60, lastEventAt: now - age)
    }
    func urgent(_ sessions: Session...) -> String? {
        mostUrgentSession(sessions, now: now)?.id
    }
    let working = session("working", .working, age: 1)
    let done = session("done", .done, age: 100)
    let needsYou = session("needs", .needsYou, age: 1000)
    check("session: needs you is first", urgent(working, done, needsYou), "needs")
    check("session: done before working", urgent(working, done), "done")
    check("session: working", urgent(working), "working")
    check("session: newest of equals", urgent(done, session("newer", .done, age: 5)), "newer")
    check("session: stopped is not shown", urgent(session("s", .stopped, age: 1)), nil)
    check("session: at 15 minutes", urgent(session("w", .working, age: 900)), "w")
    check("session: inactive after 15 minutes", urgent(session("w", .working, age: 901)), nil)
    check("session: none", urgent(), nil)
    check("session: old done gives way to working",
          urgent(session("old", .done, age: 901), working), "working")
    let hour12 = 12 * hour
    let all = [
        session("inactive", .working, age: 901), session("stopped", .stopped, age: 1), working,
        session("older", .done, age: 5000), done, needsYou, session("gone", .needsYou, age: hour12 + 1),
    ]
    check("session list: order, and hidden after 12 hours",
          sessionsByUrgency(all, now: now).map(\.id),
          ["needs", "done", "older", "working", "stopped", "inactive"])
    check("session list: inactive label", all[0].statusText(now: now), "Inactive")
    check("session list: inactive time", all[0].timeText(now: now), "15m ago")
    check("session: working time", working.timeText(now: now), "1m")
    check("session: time since done", done.timeText(now: now), "1m ago")

    let files = FileManager.default
    let folder = files.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? files.removeItem(at: folder) }
    let reader = SessionsReader(stateFolder: folder)
    check("sessions: missing folder", reader.read(), [])
    check("sessions: does not create the folder", files.fileExists(atPath: folder.path), false)

    let sessionsFolder = folder.appendingPathComponent("sessions")
    try files.createDirectory(at: sessionsFolder, withIntermediateDirectories: true)
    let good = """
    {"session_id": "a", "project": "p", "status": "needs_you",
     "turn_started_at": 1799999000, "last_event_at": 1799999500}
    """
    for (name, text) in [("a.json", good), ("b.json", "{broken"), ("a.json.tmp", good)] {
        let file = sessionsFolder.appendingPathComponent(name)
        try text.write(to: file, atomically: true, encoding: .utf8)
    }
    check("sessions: skips damaged and temporary files", reader.read(),
          [Session(id: "a", project: "p", status: .needsYou,
                   turnStartedAt: 1_799_999_000, lastEventAt: 1_799_999_500)])
}

func checkPinSettings() {
    // A separate preferences store, so the app's real settings are not touched.
    // A full path as the name keeps the store in a temporary folder.
    let folder = FileManager.default.temporaryDirectory
        .appendingPathComponent(UUID().uuidString)
    let store = UserDefaults(suiteName: folder.appendingPathComponent("store").path)!
    defer { try? FileManager.default.removeItem(at: folder) }

    let settings = PinSettings(store: store)
    check("settings: default opacity", settings.opacity, 0.6)
    check("settings: click-through is off", settings.isClickThrough, false)
    check("settings: fade text is off", settings.fadesText, false)
    check("settings: no position yet", settings.position, nil)

    var changeCount = 0
    settings.onChange = { changeCount += 1 }
    settings.isPinned = true
    settings.opacity = 0.35
    settings.fadesText = true
    settings.isClickThrough = true
    settings.position = CGPoint(x: -300, y: 40.5)
    check("settings: reports changes", changeCount, 4)

    let restarted = PinSettings(store: store)
    check("settings: keeps pinned", restarted.isPinned, true)
    check("settings: keeps opacity", restarted.opacity, 0.35)
    check("settings: keeps fade text", restarted.fadesText, true)
    check("settings: keeps click-through", restarted.isClickThrough, true)
    check("settings: keeps position", restarted.position, CGPoint(x: -300, y: 40.5))

    store.set(0.0, forKey: "opacity")
    check("settings: never invisible", PinSettings(store: store).opacity, 0.1)
}

func checkPinnedPosition() {
    let size = CGSize(width: 200, height: 100)
    let main = CGRect(x: 0, y: 0, width: 1000, height: 800)
    let left = CGRect(x: -1000, y: 0, width: 1000, height: 800)
    func origin(_ saved: CGPoint?, _ screens: [CGRect]) -> CGPoint {
        pinnedWindowOrigin(saved: saved, size: size, screens: screens)
    }
    let topRight = CGPoint(x: 784, y: 684)
    let onLeft = CGPoint(x: -500, y: 300)
    check("position: default is top right", origin(nil, [main, left]), topRight)
    check("position: saved", origin(CGPoint(x: 10, y: 20), [main]), CGPoint(x: 10, y: 20))
    check("position: second screen", origin(onLeft, [main, left]), onLeft)
    check("position: screen was unplugged", origin(onLeft, [main]), topRight)
}

func checkLimitAlerts() {
    var engine = AlertEngine(sentForReset: [:])
    // Returns the titles of the new alerts.
    func titles(_ fiveHour: LimitWindow?, _ sevenDay: LimitWindow? = nil) -> [String] {
        let limits = UsageLimits(fiveHour: fiveHour, sevenDay: sevenDay)
        return engine.check(limits: limits, sessions: [], now: now).map(\.title)
    }
    let soon = minute // Close to the reset, so there is no pace alert.
    check("alert: below 80", titles(window(79, resetsIn: soon)), [])
    check("alert: 80", titles(window(80, resetsIn: soon)), ["5-hour limit at 80%"])
    check("alert: 80 only once", titles(window(85, resetsIn: soon)), [])
    check("alert: 95", titles(window(95, resetsIn: soon)), ["5-hour limit at 95%"])
    check("alert: 95 only once", titles(window(99, resetsIn: soon)), [])
    check("alert: weekly is separate", titles(nil, window(81, resetsIn: hour)),
          ["Weekly limit at 81%"])

    engine = AlertEngine(sentForReset: engine.sentForReset)
    check("alert: not repeated after a restart", titles(window(99, resetsIn: soon)), [])
    check("alert: reset time off by a second", titles(window(99, resetsIn: soon + 1)), [])
    check("alert: new window", titles(window(82, resetsIn: soon + 20 * minute)),
          ["5-hour limit at 82%"])

    engine = AlertEngine(sentForReset: [:])
    check("alert: jump past both sends one", titles(window(97, resetsIn: soon)),
          ["5-hour limit at 97%"])
    check("alert: nothing left after a jump", titles(window(97, resetsIn: soon)), [])

    engine = AlertEngine(sentForReset: [:])
    check("alert: old data", titles(window(97, resetsIn: soon, age: 901)), [])
    check("alert: after the reset", titles(window(97, resetsIn: 0)), [])
    check("alert: pace", titles(window(50, resetsIn: 3 * hour)),
          ["5-hour limit may run out early"])
    check("alert: pace only once", titles(window(55, resetsIn: 3 * hour)), [])
}

func checkSessionAlerts() {
    var engine = AlertEngine(sentForReset: [:])
    func session(_ status: SessionStatus, started: Double, lasted: Double) -> Session {
        Session(id: "a", project: "demo", status: status,
                turnStartedAt: now + started, lastEventAt: now + started + lasted)
    }
    func titles(_ sessions: Session...) -> [String] {
        engine.check(limits: nil, sessions: sessions, now: now).map(\.title)
    }
    check("alert: not for sessions from before the start",
          titles(session(.needsYou, started: 0, lasted: 5)), [])
    check("alert: still waiting", titles(session(.needsYou, started: 0, lasted: 5)), [])
    check("alert: working", titles(session(.working, started: 0, lasted: 10)), [])
    check("alert: needs you", titles(session(.needsYou, started: 0, lasted: 15)),
          ["Claude needs you"])
    check("alert: done after more than 2 minutes",
          titles(session(.done, started: 0, lasted: 121)), ["Claude is done"])
    check("alert: done only once", titles(session(.done, started: 0, lasted: 125)), [])
    check("alert: short turn", titles(session(.done, started: 200, lasted: 120)), [])
    check("alert: next long turn", titles(session(.done, started: 400, lasted: 300)),
          ["Claude is done"])
    check("alert: stopped", titles(session(.stopped, started: 800, lasted: 300)), [])
    check("alert: session ended", titles(), [])
    check("alert: new session needs you", titles(session(.needsYou, started: 900, lasted: 1)),
          ["Claude needs you"])
}

checkCountdown()
checkLimitAlerts()
checkSessionAlerts()
try checkSessions()
checkPinSettings()
checkPinnedPosition()
checkForecast()
checkMenuBar()
checkMessages()
try checkReader()

print("\n\(checkCount) checks, \(failureCount) failed")
exit(failureCount == 0 ? 0 : 1)
