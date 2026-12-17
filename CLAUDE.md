# Claude Meter

Personal macOS menu bar app for Claude Code usage limits. Read `PLAN.md` before
doing any work. It is the source of truth.

## Rules
- Work on one phase at a time. Stop at the end of each phase and wait.
- Never edit `~/.claude/settings.json` without showing the diff and getting a
  clear yes in chat, even in auto mode.
- Tests use temporary folders, never the real `~/.claude` or state folder.
- No network calls, logins, or cookies.
- Ask before adding a dependency or a feature that is not in the plan.

## Code style
- Readable Python: small functions, descriptive names, short comments. No dense
  one-liners.
- The user knows Python and C++ but may be new to Swift. Keep Swift simple and
  comment anything Swift-specific.
- No em dashes in docs, comments, or UI text.
