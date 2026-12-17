"""Claude Code hook: save one small status file per session.

Never prints to stdout: Claude Code would add that text to the conversation.
Never saves prompts, messages, or tool input.
"""

import json
import re
import sys
import time
from pathlib import Path

from claude_meter_common import (
    file_lock,
    get_state_dir,
    read_json_object,
    write_json_atomic,
)

STATUS_BY_EVENT = {
    "UserPromptSubmit": "working",
    "PostToolUse": "working",
    "PostToolUseFailure": "working",
    "PermissionRequest": "needs_you",
    "Stop": "done",
    "StopFailure": "stopped",
    "Interrupt": "stopped",
}
TOOL_FINISHED_EVENTS = {"PostToolUse", "PostToolUseFailure"}
FINISHED_STATUSES = {"done", "stopped"}
SAFE_SESSION_ID = re.compile(r"[A-Za-z0-9_-]+")


def get_project_name(cwd):
    if not isinstance(cwd, str) or not cwd:
        return "unknown"
    return Path(cwd).name or cwd


def next_session(saved, event, now):
    """Return the new session record, or None to leave things as they are."""
    event_name = event["hook_event_name"]
    starts_turn = event_name == "UserPromptSubmit"

    # Only a prompt creates a record. Otherwise a late background hook could
    # bring back a session that has already ended.
    if not saved and not starts_turn:
        return None

    # A late tool event must not turn a finished turn back to working.
    is_finished = saved.get("status") in FINISHED_STATUSES
    if is_finished and event_name in TOOL_FINISHED_EVENTS:
        return None

    timestamp = int(now)
    return {
        "session_id": event["session_id"],
        # Keep the first name, because cwd changes when Claude runs cd.
        "project": saved.get("project") or get_project_name(event.get("cwd")),
        "status": STATUS_BY_EVENT[event_name],
        "turn_started_at": timestamp if starts_turn else saved.get("turn_started_at"),
        "last_event_at": timestamp,
    }


def handle_event(event, now):
    session_id = event.get("session_id")
    event_name = event.get("hook_event_name")
    if not isinstance(session_id, str) or not SAFE_SESSION_ID.fullmatch(session_id):
        return
    if event_name != "SessionEnd" and event_name not in STATUS_BY_EVENT:
        return

    state_dir = get_state_dir()
    session_path = state_dir / "sessions" / f"{session_id}.json"
    with file_lock(state_dir / "sessions.lock"):
        if event_name == "SessionEnd":
            session_path.unlink(missing_ok=True)
            return
        session = next_session(read_json_object(session_path), event, now)
        if session is not None:
            session_path.parent.mkdir(exist_ok=True)
            write_json_atomic(session_path, session)


def main():
    event = json.loads(sys.stdin.buffer.read())
    if isinstance(event, dict):
        handle_event(event, time.time())


if __name__ == "__main__":
    try:
        main()
    except Exception as error:
        # Exit code 2 would block Claude Code, so always exit 0.
        print(f"claude-meter hook: {type(error).__name__}", file=sys.stderr)
    sys.exit(0)
