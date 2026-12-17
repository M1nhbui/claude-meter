"""Claude Code status line: save usage limits and print a short summary."""

import json
import math
import subprocess
import sys
import time

from claude_meter_common import (
    file_lock,
    get_state_dir,
    read_json_object,
    write_json_atomic,
)

WINDOW_LABELS = {"five_hour": "5h", "seven_day": "7d"}
PREVIOUS_COMMAND_TIMEOUT_SECONDS = 5


def is_valid_number(value):
    if isinstance(value, bool) or not isinstance(value, (int, float)):
        return False
    return math.isfinite(value) and value >= 0


def is_valid_window(window):
    return (
        isinstance(window, dict)
        and is_valid_number(window.get("used_percentage"))
        and is_valid_number(window.get("resets_at"))
    )


def choose_window(saved, incoming, now):
    """Pick the newer of two reports about one limit window."""
    if not is_valid_window(incoming):
        return saved
    if is_valid_window(saved):
        if incoming["resets_at"] < saved["resets_at"]:
            return saved
        same_window = incoming["resets_at"] == saved["resets_at"]
        if same_window and incoming["used_percentage"] < saved["used_percentage"]:
            return saved
    return {
        "used_percentage": incoming["used_percentage"],
        "resets_at": incoming["resets_at"],
        "updated_at": int(now),
    }


def merge_limits(saved, incoming, now):
    """Compare each window separately. A missing window keeps its saved value."""
    merged = {}
    for name in WINDOW_LABELS:
        window = choose_window(saved.get(name), incoming.get(name), now)
        if is_valid_window(window):
            merged[name] = window
    return merged


def update_limits(incoming, now):
    """Merge new limits into limits.json and return the result."""
    state_dir = get_state_dir()
    limits_path = state_dir / "limits.json"
    try:
        with file_lock(state_dir / "limits.lock"):
            saved = read_json_object(limits_path)
            merged = merge_limits(saved, incoming, now)
            if merged != saved:
                write_json_atomic(limits_path, merged)
            return merged
    except OSError:
        # Covers a busy lock too: TimeoutError is an OSError.
        # Still show something useful when saving is not possible.
        return merge_limits(read_json_object(limits_path), incoming, now)


def format_limits(limits, now):
    """Return text such as "5h 71% | 7d 41%"."""
    parts = []
    for name, label in WINDOW_LABELS.items():
        window = limits.get(name)
        if window and window["resets_at"] > now:
            parts.append(f"{label} {round(window['used_percentage'])}%")
        else:
            parts.append(f"{label} --")
    return " | ".join(parts)


def run_previous_status_line(raw_input):
    """Run the status line command that was set before Claude Meter, if any."""
    install_info = read_json_object(get_state_dir() / "install.json")
    previous = install_info.get("previous_status_line")
    command = previous.get("command") if isinstance(previous, dict) else None
    if not isinstance(command, str) or not command:
        return b""
    try:
        result = subprocess.run(
            command,
            shell=True,
            input=raw_input,
            stdout=subprocess.PIPE,
            stderr=subprocess.DEVNULL,
            timeout=PREVIOUS_COMMAND_TIMEOUT_SECONDS,
        )
    except (OSError, subprocess.SubprocessError):
        return b""
    return result.stdout.rstrip(b"\n")


def read_rate_limits(raw_input):
    try:
        data = json.loads(raw_input)
    except ValueError:
        return {}
    limits = data.get("rate_limits") if isinstance(data, dict) else None
    return limits if isinstance(limits, dict) else {}


def main():
    raw_input = sys.stdin.buffer.read()
    now = time.time()
    # Save first, so a slow previous command cannot delay the data.
    limits = update_limits(read_rate_limits(raw_input), now)
    previous_output = run_previous_status_line(raw_input)
    if previous_output:
        sys.stdout.buffer.write(previous_output + b"\n")
    sys.stdout.buffer.write(format_limits(limits, now).encode() + b"\n")
    sys.stdout.buffer.flush()


if __name__ == "__main__":
    try:
        main()
    except Exception as error:
        # A failing script blanks the status line, so report and exit 0.
        print(f"claude-meter status line: {error}", file=sys.stderr)
        print("5h -- | 7d --")
    sys.exit(0)
