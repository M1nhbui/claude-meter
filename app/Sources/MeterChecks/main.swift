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
let day: Double = 86_400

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

    func spare(_ used: Double, resetsIn: Double) -> Double {
        PaceForecast.percentageToSpare(for: window(used, resetsIn: resetsIn), now: now)
    }
    // 40% in 4h means 50% after 5h.
    check("to spare: steady pace", spare(40, resetsIn: hour), 50)
    check("to spare: even pace", spare(50, resetsIn: 2.5 * hour), 0)
    check("to spare: never below 0", spare(90, resetsIn: 3 * hour), 0)
    check("to spare: nothing used", spare(0, resetsIn: hour), 100)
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

func checkAnswer() {
    // `now` is a Friday in this time zone.
    let utc = TimeZone(identifier: "UTC")!
    func answer(_ fiveHour: LimitWindow?, _ sevenDay: LimitWindow? = nil) -> Answer {
        Answer.make(state: loaded(fiveHour, sevenDay), now: now, timeZone: utc)
    }
    func headline(_ fiveHour: LimitWindow?, _ sevenDay: LimitWindow? = nil) -> String {
        answer(fiveHour, sevenDay).headline
    }
    let lasting = window(40, resetsIn: hour)
    let tooFast = window(50, resetsIn: 3 * hour)
    let fullFiveHour = window(100, resetsIn: 48 * minute)
    let lastingWeek = window(40, resetsIn: 4 * day)
    let fastWeek = window(60, resetsIn: 4 * day)
    let fullWeek = window(100, resetsIn: 30 * hour)

    // Each case on its own.
    let missing = Answer.make(state: .missing, now: now)
    check("answer: no data", missing.headline, "No usage data")
    check("answer: no data, icon", missing.icon, .clock)
    let unreadable = Answer.make(state: .unreadable, now: now)
    check("answer: unreadable", unreadable.headline, "No usage data")
    check("answer: unreadable has its own help", unreadable.detail != missing.detail, true)
    check("answer: old data", answer(window(62, resetsIn: hour, age: 42 * minute)),
          Answer(icon: .clock, headline: "Data is 42m old",
                 detail: "Updates when you use Claude Code", level: nil))
    check("answer: weekly limit reached", answer(lasting, fullWeek),
          Answer(icon: .warning, headline: "Weekly limit reached",
                 detail: "Resets in 1d 6h", level: .critical))
    check("answer: 5-hour limit reached", answer(fullFiveHour, lastingWeek),
          Answer(icon: .warning, headline: "5-hour limit reached",
                 detail: "Resets in 48m", level: .critical))
    check("answer: 5-hour runs out", answer(tooFast, lastingWeek),
          Answer(icon: .warning, headline: "Runs out in 2h 0m",
                 detail: "1h 0m before the reset", level: .warning))
    check("answer: week runs out", answer(lasting, fastWeek),
          Answer(icon: .warning, headline: "Week runs out Sunday",
                 detail: "Use about 10% a day to last", level: .warning))
    check("answer: lasts", answer(lasting, lastingWeek),
          Answer(icon: .check, headline: "Lasts until the reset",
                 detail: "About 50% to spare at this pace", level: .normal))
    check("answer: too early", answer(window(1, resetsIn: 4 * hour), lastingWeek),
          Answer(icon: .clock, headline: "Too early to tell",
                 detail: "A forecast appears as you use Claude", level: nil))

    // Two cases at once: the earlier row of the table wins.
    let oldFullWeek = window(100, resetsIn: day, age: 901)
    check("answer: old data before a full week",
          headline(window(100, resetsIn: hour, age: 901), oldFullWeek), "Data is 15m old")
    check("answer: week before 5-hour, both full", headline(fullFiveHour, fullWeek),
          "Weekly limit reached")
    check("answer: full week before running out", headline(tooFast, fullWeek),
          "Weekly limit reached")
    check("answer: full 5-hour before a fast week", headline(fullFiveHour, fastWeek),
          "5-hour limit reached")
    check("answer: 5-hour before a fast week", headline(tooFast, fastWeek), "Runs out in 2h 0m")
    check("answer: fast week when it is too early for 5-hour",
          headline(window(1, resetsIn: 4 * hour), fastWeek), "Week runs out Sunday")

    // Limits of the rules.
    check("answer: 15 minutes is not old", headline(window(40, resetsIn: hour, age: 900)),
          "Lasts until the reset")
    check("answer: newest update counts",
          headline(window(40, resetsIn: hour, age: hour), lastingWeek), "Too early to tell")
    check("answer: 99% is not reached", headline(window(99, resetsIn: minute)),
          "Lasts until the reset")
    check("answer: full, but has reset", headline(window(100, resetsIn: 0), lastingWeek),
          "Too early to tell")
    check("answer: full week, but has reset", headline(lasting, window(100, resetsIn: 0)),
          "Lasts until the reset")
    check("answer: nothing to spare", answer(window(50, resetsIn: 2.5 * hour)).detail,
          "Less than 1% to spare at this pace")
    check("answer: tiny weekly budget", answer(lasting, window(99, resetsIn: 2 * day)).detail,
          "Use less than 1% a day to last")
    check("answer: red from 90%", answer(window(90, resetsIn: hour)).level, .critical)
    check("answer: amber below 90%", answer(window(89, resetsIn: hour)).level, .warning)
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
    func pinned(_ sessions: Session...) -> [String] {
        PinnedSessions(sessions: sessions, now: now).shown.map(\.id)
    }
    let working = session("working", .working, age: 1)
    let done = session("done", .done, age: 100)
    let needsYou = session("needs", .needsYou, age: 1000)
    check("pinned: order", pinned(working, done, needsYou), ["needs", "done", "working"])
    check("pinned: newest of equals",
          pinned(done, session("newer", .done, age: 5)), ["newer", "done"])
    check("pinned: stopped is not shown", pinned(session("s", .stopped, age: 1)), [])
    check("pinned: working at 15 minutes", pinned(session("w", .working, age: 900)), ["w"])
    check("pinned: inactive after 15 minutes", pinned(session("w", .working, age: 901)), [])
    check("pinned: done at 15 minutes", pinned(session("d", .done, age: 900)), ["d"])
    check("pinned: done after 15 minutes", pinned(session("d", .done, age: 901), working),
          ["working"])
    check("pinned: needs you stays", pinned(session("n", .needsYou, age: 11 * hour)), ["n"])
    check("pinned: hidden after 12 hours",
          pinned(session("n", .needsYou, age: 12 * hour + 1)), [])
    check("pinned: none", pinned(), [])

    let more = [session("w2", .working, age: 2), session("w3", .working, age: 3)]
    let ignored = [session("s", .stopped, age: 1), session("i", .working, age: 901)]
    let five = PinnedSessions(sessions: more + ignored + [working, done, needsYou], now: now)
    check("pinned: at most three", five.shown.map(\.id), ["needs", "done", "working"])
    check("pinned: counts only relevant sessions", five.hiddenCount, 2)
    check("pinned: three need no extra row",
          PinnedSessions(sessions: ignored + [working, done, needsYou], now: now).hiddenCount, 0)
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
    check("settings: blur is off", settings.blursBackground, false)
    check("settings: no position yet", settings.topLeft, nil)

    var changeCount = 0
    settings.onChange = { changeCount += 1 }
    settings.isPinned = true
    settings.opacity = 0.35
    settings.fadesText = true
    settings.isClickThrough = true
    settings.blursBackground = true
    settings.topLeft = CGPoint(x: -300, y: 40.5)
    check("settings: reports changes", changeCount, 5)

    let restarted = PinSettings(store: store)
    check("settings: keeps pinned", restarted.isPinned, true)
    check("settings: keeps opacity", restarted.opacity, 0.35)
    check("settings: keeps fade text", restarted.fadesText, true)
    check("settings: keeps click-through", restarted.isClickThrough, true)
    check("settings: keeps blur", restarted.blursBackground, true)
    check("settings: keeps position", restarted.topLeft, CGPoint(x: -300, y: 40.5))

    // A position from an older version is the bottom edge.
    store.removeObject(forKey: "positionTop")
    store.set(100.0, forKey: "positionY")
    check("settings: converts the old position", PinSettings(store: store).topLeft,
          CGPoint(x: -300, y: 192))

    store.set(0.0, forKey: "opacity")
    check("settings: never invisible", PinSettings(store: store).opacity, 0.1)
}

func checkPinnedPosition() {
    let main = CGRect(x: 0, y: 0, width: 1000, height: 800)
    let left = CGRect(x: -1000, y: 0, width: 1000, height: 800)
    func origin(_ topLeft: CGPoint?, _ screens: [CGRect], height: CGFloat = 100) -> CGPoint {
        pinnedWindowOrigin(topLeft: topLeft, size: CGSize(width: 200, height: height),
                           screens: screens)
    }
    let topRight = CGPoint(x: 784, y: 684)
    let saved = CGPoint(x: 10, y: 400)
    let onLeft = CGPoint(x: -500, y: 400)
    check("position: default is top right", origin(nil, [main, left]), topRight)
    check("position: default keeps its top", origin(nil, [main], height: 150).y + 150, 784)
    check("position: saved", origin(saved, [main]), CGPoint(x: 10, y: 300))
    check("position: grows downward", origin(saved, [main], height: 150), CGPoint(x: 10, y: 250))
    check("position: second screen", origin(onLeft, [main, left]), CGPoint(x: -500, y: 300))
    check("position: screen was unplugged", origin(onLeft, [main]), topRight)

    let low = CGPoint(x: 10, y: 80)
    check("position: never below the screen", origin(low, [main]), CGPoint(x: 10, y: 0))
    check("position: returns when it fits again", origin(low, [main], height: 60),
          CGPoint(x: 10, y: 20))
}

func checkPinnedLimits() {
    func texts(_ fiveHour: LimitWindow?, _ sevenDay: LimitWindow?) -> [String?] {
        let limits = PinnedLimits(state: loaded(fiveHour, sevenDay), now: now)
        return [limits.fiveHour, limits.sevenDay]
    }
    let fiveHour = window(37, resetsIn: 130 * minute)
    let week = window(41, resetsIn: 3 * day)
    check("pinned limits: both", texts(fiveHour, week), ["5h 37%, 2h 10m", "7d 41%"])
    check("pinned limits: reset", texts(window(90, resetsIn: 0), week), ["5h Reset", "7d 41%"])
    check("pinned limits: week reset", texts(fiveHour, window(90, resetsIn: -1)),
          ["5h 37%, 2h 10m", "7d Reset"])
    check("pinned limits: one missing", texts(nil, week), ["5h No data yet", "7d 41%"])
    check("pinned limits: both missing", texts(nil, nil), ["No data yet", nil])
    check("pinned limits: no file",
          PinnedLimits(state: .missing, now: now).fiveHour, "No data yet")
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
    check("alert: no usage alert after the reset", titles(window(90, resetsIn: 0)), [])
    check("alert: pace", titles(window(50, resetsIn: 3 * hour)),
          ["5-hour limit may run out early"])
    check("alert: pace only once", titles(window(55, resetsIn: 3 * hour)), [])
}

func checkBackAlerts() {
    let fiveHourBack = ["Your 5-hour limit is back"]
    let weeklyBack = ["Your weekly limit is back"]

    var engine = AlertEngine(sentForReset: [:])
    func titles(_ fiveHour: LimitWindow?, _ sevenDay: LimitWindow? = nil,
                after seconds: Double = 0) -> [String] {
        let limits = UsageLimits(fiveHour: fiveHour, sevenDay: sevenDay)
        return engine.check(limits: limits, sessions: [], now: now + seconds).map(\.title)
    }
    // Same as above, but for an app that has not sent anything yet.
    func firstTitles(_ fiveHour: LimitWindow?, _ sevenDay: LimitWindow? = nil) -> [String] {
        engine = AlertEngine(sentForReset: [:])
        return titles(fiveHour, sevenDay)
    }

    check("back: 95%", firstTitles(window(95, resetsIn: 0)), fiveHourBack)
    check("back: 94%", firstTitles(window(94, resetsIn: 0)), [])
    check("back: weekly 95%", firstTitles(nil, window(95, resetsIn: 0)), weeklyBack)
    check("back: weekly 94%", firstTitles(nil, window(94, resetsIn: 0)), [])
    // The weekly data of someone who ran out days ago.
    check("back: old data", firstTitles(nil, window(100, resetsIn: 0, age: 3 * day)), weeklyBack)

    // Idle since the data was saved. Time passes, the file stays the same.
    let idle = window(100, resetsIn: 10, age: hour)
    check("back: before the reset", firstTitles(idle), [])
    check("back: one second before", titles(idle, after: 9), [])
    check("back: at the reset", titles(idle, after: 10), fiveHourBack)
    check("back: only once", titles(idle, after: 11), [])
    engine = AlertEngine(sentForReset: engine.sentForReset)
    check("back: not repeated after a restart", titles(idle, after: 60), [])
    check("back: next window", titles(window(96, resetsIn: 5 * hour), after: 5 * hour),
          fiveHourBack)

    // The Mac was asleep or the app was closed at the reset.
    let twoHours = 2 * hour
    check("back: just under 2 hours late",
          firstTitles(window(100, resetsIn: -twoHours + 1, age: twoHours)), fiveHourBack)
    check("back: 2 hours late", firstTitles(window(100, resetsIn: -twoHours, age: twoHours)), [])
    check("back: weekly 2 hours late", firstTitles(nil, window(100, resetsIn: -twoHours)), [])

    let usedUp = window(100, resetsIn: 30 * minute, age: day)
    check("back: not while weekly is used up",
          firstTitles(window(100, resetsIn: 0), usedUp), [])
    check("back: then only the weekly alert",
          titles(window(100, resetsIn: 0), usedUp, after: 30 * minute), weeklyBack)
    let almostUsedUp = window(99, resetsIn: day, age: day)
    check("back: weekly at 99% does not stop it",
          firstTitles(window(100, resetsIn: 0), almostUsedUp), fiveHourBack)
    check("back: weekly was used up but has reset",
          firstTitles(window(100, resetsIn: 0), window(100, resetsIn: -3 * hour)), fiveHourBack)
}

func checkWeeklyBudget() {
    func budget(_ used: Double, daysLeft: Double, age: Double = 0) -> WeeklyBudget? {
        WeeklyBudget.make(for: window(used, resetsIn: daysLeft * day, age: age), now: now)
    }
    func text(_ used: Double, daysLeft: Double) -> String? {
        budget(used, daysLeft: daysLeft)?.tileText
    }

    // 40% in 3 days means the other 60% takes 4.5 days. The reset is 4 away.
    check("weekly: lasts", budget(40, daysLeft: 4), .lastsUntilReset(dailyPercentage: 15))
    check("weekly: lasts, text", text(40, daysLeft: 4), "Use 15% a day")
    // 60% in 3 days means the other 40% takes 2 days.
    check("weekly: too fast", budget(60, daysLeft: 4),
          .runsOutEarly(at: now + 2 * day, dailyPercentage: 10))
    check("weekly: too fast, text", text(60, daysLeft: 4), "Use 10% a day")
    check("weekly: even pace", budget(50, daysLeft: 3.5),
          .lastsUntilReset(dailyPercentage: 50 / 3.5))
    check("weekly: tiny budget", text(99, daysLeft: 2), "Use under 1% a day")

    check("weekly: exactly 1 day left", budget(40, daysLeft: 1),
          .lastsUntilReset(dailyPercentage: 60))
    check("weekly: less than 1 day left", text(53, daysLeft: 0.99), "47% left")
    check("weekly: last day, even if too fast", budget(99, daysLeft: 0.99),
          .lastDay(percentageLeft: 1))

    check("weekly: 100%", budget(100, daysLeft: 3), .limitReached)
    check("weekly: no budget at 100%", text(100, daysLeft: 3), nil)
    check("weekly: 100% on the first day", budget(100, daysLeft: 6.5), .limitReached)
    check("weekly: 100% on the last day", budget(100, daysLeft: 0.5), .limitReached)

    let secondsShort = 1 / day
    check("weekly: first 24 hours", budget(30, daysLeft: 6 + secondsShort), nil)
    check("weekly: at 24 hours", budget(30, daysLeft: 6) != nil, true)
    check("weekly: below 3%", budget(2.9, daysLeft: 3), nil)
    check("weekly: at 3%", budget(3, daysLeft: 3) != nil, true)
    check("weekly: below 3% on the last day", budget(2.9, daysLeft: 0.5), nil)

    check("weekly: same text after 16 minutes", budget(40, daysLeft: 4, age: 16 * minute),
          .lastsUntilReset(dailyPercentage: 15))
    check("weekly: data is 24 hours old", budget(40, daysLeft: 4, age: day) != nil, true)
    check("weekly: data is older", budget(40, daysLeft: 4, age: day + 1), nil)
    check("weekly: after the reset", budget(40, daysLeft: 0), nil)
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
checkBackAlerts()
checkWeeklyBudget()
checkSessionAlerts()
try checkSessions()
checkPinSettings()
checkPinnedPosition()
checkPinnedLimits()
checkForecast()
checkMenuBar()
checkAnswer()
try checkReader()

print("\n\(checkCount) checks, \(failureCount) failed")
exit(failureCount == 0 ? 0 : 1)
