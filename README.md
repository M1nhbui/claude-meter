<p align="center">
  <img src="docs/logo.png" alt="Claude Meter logo" width="128">
</p>

# Claude Meter

A small macOS menu bar app that shows your Claude Code usage limits and what
your sessions are doing.

![The dropdown and the pinned window, with sample data](docs/screenshot.png)

- **Limits:** 5-hour and weekly usage, with a countdown to each reset.
- **Forecast:** if your pace reaches the 5-hour limit early, and how much you can
  use per day to make the weekly limit last.
- **Sessions:** which ones are working, done, or waiting for you.
- **Pinned window:** a small window that stays on top. You can drag it, fade it,
  or let clicks pass through it. Control + Option + C shows or hides it.
- **Alerts:** at 80% and 95% usage, when your pace is too fast, when a session
  needs you or finishes a long task, and when a used-up limit is back.

Everything stays on your Mac. The app makes no network calls and needs no login.

This is an unofficial project. It is not made or supported by Anthropic.

## What you need

- macOS 15 or later on Apple silicon. It was made on macOS 27, and the tests
  also pass on macOS 15 and 26. macOS 14 and Intel Macs may work, but are untested.
- [Claude Code](https://code.claude.com/docs), used in a terminal, with a paid
  Claude plan such as Pro or Max. API key accounts have no usage limits to show.
- Apple's Command Line Tools. Install them with `xcode-select --install`. You do
  not need Xcode.

## Install

```sh
git clone https://github.com/M1nhbui/claude-meter.git
cd claude-meter
make setup
```

This does two things:

1. It builds the app, puts it in `/Applications`, and opens it.
2. It shows the exact changes to your Claude Code settings in
   `~/.claude/settings.json`. Type `yes` to accept them. Your existing settings,
   hooks, and status line are kept, and a backup is saved next to the file.

Then send a prompt in Claude Code. The numbers appear after the first answer.
Click the ring in the menu bar to see everything, and turn on **Pin to screen**
or **Launch at login** there if you like.

There is no ready-made app to download, because macOS blocks downloaded apps
that are not signed with a paid Apple developer certificate. An app that you
build yourself does not have this problem.

## Update

```sh
git pull
make setup
```

It asks again only if the settings need to change.

## Uninstall

```sh
make uninstall
```

This removes the app, then shows the settings changes and asks before making
them. Saved data stays in `~/Library/Application Support/ClaudeMeter`. You can
delete that folder.

## If something is wrong

| Problem | What to do |
|---|---|
| "No data" in the menu bar | Send a prompt in Claude Code and wait for the answer. If it stays, run `make setup` and type `yes`. |
| Limits are gray | The data is more than 15 minutes old. It updates when you use Claude Code in a terminal. |
| Numbers differ from `/usage` | Usage in the Claude app or on claude.ai shows up after your next Claude Code prompt. |
| Nothing updates in the VS Code chat panel | The limits come from the status line, which is a terminal feature. Use `claude` in the VS Code terminal. |
| A session says "Needs you" after you approved a tool | It changes when that tool finishes. |
| No alerts | Allow Claude Meter in System Settings > Notifications. |

## How it works

Claude Code runs two small Python scripts. The status line script saves your
limits, and the hook script saves the status of each session. The app only reads
those files.

The scripts save percentages, reset times, project folder names, and session
status. They never save prompts, answers, or tool input.

## Development

```sh
make test    # run all tests
make run     # build and open the app without installing it
```

[PLAN.md](PLAN.md) describes every rule the app follows. There are no
dependencies besides Swift and Python from the Command Line Tools.

## License

[MIT](LICENSE)
