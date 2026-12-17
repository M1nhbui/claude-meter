# Claude Meter: build plan

A personal macOS menu bar app that shows Claude Code usage limits and session
status in real time. Shared as source code on GitHub. There is no ready-made
download, because that needs a paid Apple developer certificate.

## 1. What the user sees

### Menu bar item
- Small ring plus text, for example `71% · 1h 48m` (5-hour usage, time to reset).
- Teal below 70%, amber from 70%, red from 90%, gray for old data. The shades
  differ for light and dark mode. Color is never the only signal: every status
  also has an icon or a word.

### Dropdown (click the menu bar item)
Tiles on the normal macOS popover background, from top to bottom:
1. An amber tile for each session that needs the user.
2. The answer: will the usage last? See "Answer" in section 3.
3. 5-hour and weekly limits side by side: percentage, bar, time to reset. Below
   that, the reset clock time (5-hour) or the daily budget (weekly).
4. The other sessions, two per row: Done, Working, Stopped, Inactive. Scrolls
   after 6.
5. Settings, only while open, and closed each time the dropdown opens: Pin to
   screen, Opacity, Blur background, Fade text too, Click-through, Launch at
   login, Quit.
6. "Updated Ns ago", a pin button, and a settings button.

### Pinned window
- Up to 3 sessions that need attention, in the dropdown order, then "2 more" if
  there are others. Skips Stopped, Inactive, and Done after 15 minutes.
- One row with the answer icon and both limits: `5h 37%, 2h 10m` and `7d 41%`.
- The height follows the number of rows. The top edge stays in place, and the
  window never goes below the screen.
- Floats above other windows and follows the user across desktops. Should also
  show over full-screen apps (needs testing on this Mac).
- Draggable. Clicking it must not take keyboard focus from the terminal.
- Opacity 10% to 100%, default 60%. Fades only the background by default.
  "Fade text too" fades the whole window.
- Blur background: blurs what is behind the window. Off by default, because it
  changes the gray at low opacity. Uses clear glass on macOS 26 and later, and a
  darker blur before that. Has no effect with "Fade text too".
- Click-through: clicks pass to whatever is underneath. Off by default. Always
  reversible from the dropdown.
- Default position: top-right corner. Remembers position and all settings.
- Shortcut: Control + Option + C shows or hides it.

## 2. Data flow

    Claude Code -- status line --> limits.json ----+
                \- hooks --------> sessions/*.json +--> Mac app --> dropdown + pinned window

- State folder: `~/Library/Application Support/ClaudeMeter/`
- Everything is local. No login, cookie, or network call.

### Status line script (Python)
Claude Code sends JSON on stdin. Fields used:
- `rate_limits.five_hour.used_percentage` and `.resets_at`
- `rate_limits.seven_day.used_percentage` and `.resets_at`
- `resets_at` is Unix epoch seconds.

Rules:
- `rate_limits`, or either window in it, can be absent (for example before the
  first API response). Keep the last saved value, never write 0.
- Several sessions can report at once, and an idle one can report an old value.
  Compare each window separately: a later `resets_at` replaces the old window.
  For the same `resets_at`, keep the higher percentage.
- Lock the read-compare-write step and replace the file atomically.
- Print a short line such as `5h 71% | 7d 41%` so usage also shows in the terminal.
- If a status line command already exists, keep its output working.
- Always exit 0 and stay fast. A failing script blanks the status line.

Docs: https://code.claude.com/docs/en/statusline

### Hook script (Python)
One JSON file per `session_id`, so sessions never overwrite each other. Store
project name (last folder of `cwd`), status, turn start time, last event time.

| Status | Hook event |
|---|---|
| Working | `UserPromptSubmit`, `PostToolUse`, `PostToolUseFailure` |
| Needs you | `PermissionRequest` |
| Done | `Stop` |
| Stopped | `StopFailure`, `Interrupt` |
| Removed from list | `SessionEnd` |

- Use `"async": true` for `PostToolUse`, `PostToolUseFailure`, and
  `PermissionRequest`, so they do not slow Claude Code. The turn start and end
  hooks are not async, because their order matters. `SessionEnd` is not async,
  because Claude Code is exiting. `Interrupt` ignores async.
- Every command ends in `|| true`. Python exits with 2 if the script is missing,
  and Claude Code would treat that as "block this prompt".
- Async hooks can finish out of order. A late `PostToolUse` must not turn a
  finished turn back to Working.
- Never print to stdout, never block a tool call, always exit 0.
- Do not store prompts, messages, or tool input.
- Confirm event names and fields against the docs and the installed version.

Docs: https://code.claude.com/docs/en/hooks

## 3. App behavior
- Countdown is calculated in the app and keeps going between updates.
- Pace forecast for the 5-hour window:
  `elapsed = 5h - (resets_at - now)`,
  `time_to_limit = (100 - used) * elapsed / used`.
  Warn if `time_to_limit` is shorter than the time to reset. Show nothing in the
  first 10 minutes of a window or below 3% used, because it is too noisy.
- Weekly budget:
  - `daily budget = (100 - used) / days left until resets_at`.
  - Weekly tile: "Use 18% a day", or "47% left" with less than 1 day left.
  - If the average pace does not last, the answer says so. This does not apply
    with less than 1 day left.
  - At 100% there is no budget.
  - Show nothing in the first 24 hours of the window or below 3% used.
  - Gray after 15 minutes without new data, like the limits. Hidden after 24 hours.
- Answer, the first case that applies:

  | Case | Headline | Detail |
  |---|---|---|
  | No data, or unreadable | No usage data | What to do |
  | Newest data over 15 minutes old | Data is 42m old | Updates when you use Claude Code |
  | Weekly limit at 100% | Weekly limit reached | Resets in 1d 6h |
  | 5-hour limit at 100% | 5-hour limit reached | Resets in 48m |
  | 5-hour runs out before the reset | Runs out in 13m | 35m before the reset |
  | Weekly runs out before the reset | Week runs out Friday | Use about 6% a day to last |
  | 5-hour pace lasts | Lasts until the reset | About 35% to spare at this pace |
  | No forecast yet | Too early to tell | A forecast appears as you use Claude |

  "To spare" is `100 - used * 5h / elapsed`, never below 0.
- If `resets_at` has passed, show "Reset, waiting for new data", not the old number.
- Gray out limits when the last update is more than 15 minutes old.
- Mark a Working session inactive after 15 minutes without an event.
- The pinned window ignores a Done session after 15 minutes. It stays in the list.
- Hide sessions after 12 hours without an event, because a crashed session never
  reports its end. The app does not delete the files.

### Alerts (macOS notifications)
- 5-hour or weekly usage reaches 80% and 95%, once per window each.
- Pace says the limit comes before the reset, once per window.
- "Your 5-hour limit is back" or "Your weekly limit is back", once per window:
  - Sent when `resets_at` passes, if the last known usage was 95% or higher. It
    works with old data, because nothing updates while the user is out of usage.
  - If the Mac was asleep or the app was closed, sent when the app next runs, but
    only if the reset was less than 2 hours ago.
  - The 5-hour alert is skipped if the weekly limit is at 100% and has not reset.
- A session needs the user.
- A session finishes after running more than 2 minutes.

## 4. Technical choices
- Scripts: Python 3, standard library only.
- App: Swift with SwiftUI. Use an AppKit `NSPanel` (non-activating, floating)
  for the pinned window.
- Build with Swift Package Manager and a script that makes a signed (ad hoc)
  `.app` bundle. Full Xcode should not be required.
- Menu bar only, no Dock icon.
- Global shortcut should not need Accessibility permission.

## 5. Phases
Do one phase at a time. Stop after each one for the user to test.

| Phase | Work | Done when |
|---|---|---|
| 1. Data | Python scripts, installer, uninstaller, tests with sample JSON | Files update during a real Claude Code run |
| 2. Dropdown | Menu bar item, limits, countdown, forecast | Numbers match `/usage` |
| 3. Pinned window | Always on top, drag, opacity, click-through, shortcut | Stays over VS Code and keeps its settings after a restart |
| 4. Finish | Session list, alerts, launch at login | Used for a full day without problems |

## 6. Changing ~/.claude/settings.json
This file affects every Claude Code session, including other projects.
- The installer shows the exact diff first and changes nothing by default.
- Apply only after the user approves that diff in chat.
- Make a timestamped backup, then merge. Keep all existing settings and hooks.
- Running it twice must not add duplicates.
- The uninstaller removes only what Claude Meter added.

## 7. Known limits
- Data updates only while Claude Code is active. Usage from the Claude app does
  not show until then.

## 8. Not included
Usage history, usage by project, claude.ai login, cookies, other AI tools.
