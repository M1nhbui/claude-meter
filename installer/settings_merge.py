"""Add or remove Claude Meter entries in Claude Code settings.

These functions only work on dictionaries. They never touch files.
"""

import copy
import shlex

PYTHON = "/usr/bin/python3"
HOOK_TIMEOUT_SECONDS = 5

# Turn start and end hooks are not async, because their order matters: with a
# queued prompt, Stop and the next UserPromptSubmit fire back to back.
# SessionEnd is not async, because Claude Code is exiting.
# Interrupt ignores async.
ASYNC_BY_EVENT = {
    "UserPromptSubmit": False,
    "PostToolUse": True,
    "PostToolUseFailure": True,
    "PermissionRequest": True,
    "Stop": False,
    "StopFailure": False,
    "Interrupt": False,
    "SessionEnd": False,
}


class SettingsError(Exception):
    """The settings have a shape that is not safe to edit."""


def make_command(bin_dir, script_name):
    """Build a shell command that succeeds even if the script is missing.

    Python exits with 2 for a missing file, and Claude Code treats a hook that
    exits with 2 as "block this prompt". "|| true" prevents that.
    """
    script_path = shlex.quote(str(bin_dir / script_name))
    return f"{PYTHON} {script_path} || true"


def make_hook_group(bin_dir, event_name):
    handler = {
        "type": "command",
        "command": make_command(bin_dir, "hook.py"),
        "timeout": HOOK_TIMEOUT_SECONDS,
    }
    if ASYNC_BY_EVENT[event_name]:
        handler["async"] = True
    return {"hooks": [handler]}


def check_shape(settings):
    if not isinstance(settings, dict):
        raise SettingsError("settings must be a JSON object")
    hooks = settings.get("hooks", {})
    if not isinstance(hooks, dict):
        raise SettingsError('"hooks" must be a JSON object')
    for event_name, groups in hooks.items():
        if not isinstance(groups, list):
            raise SettingsError(f'"hooks.{event_name}" must be a list')
    if not isinstance(settings.get("statusLine", {}), dict):
        raise SettingsError('"statusLine" must be a JSON object')


def is_our_command(entry, bin_dir, script_name):
    if not isinstance(entry, dict):
        return False
    script_path = shlex.quote(str(bin_dir / script_name))
    return script_path in str(entry.get("command", ""))


def has_our_status_line(settings, bin_dir):
    return is_our_command(settings.get("statusLine"), bin_dir, "statusline.py")


def without_our_hooks(groups, bin_dir):
    """Return the hook groups with only Claude Meter handlers removed."""
    remaining = []
    for group in groups:
        handlers = group.get("hooks") if isinstance(group, dict) else None
        if not isinstance(handlers, list):
            remaining.append(group)
            continue
        kept = [h for h in handlers if not is_our_command(h, bin_dir, "hook.py")]
        if len(kept) == len(handlers):
            remaining.append(group)
        elif kept:
            remaining.append({**group, "hooks": kept})
    return remaining


def add_claude_meter(settings, bin_dir):
    check_shape(settings)
    result = copy.deepcopy(settings)
    hooks = result.setdefault("hooks", {})
    for event_name in ASYNC_BY_EVENT:
        groups = hooks.get(event_name, [])
        our_group = make_hook_group(bin_dir, event_name)
        others = without_our_hooks(groups, bin_dir)
        already_installed = our_group in groups and len(others) == len(groups) - 1
        if not already_installed:
            hooks[event_name] = others + [our_group]

    # Keep options such as padding from an existing status line.
    status_line = dict(result.get("statusLine", {}))
    status_line["type"] = "command"
    status_line["command"] = make_command(bin_dir, "statusline.py")
    result["statusLine"] = status_line
    return result


def remove_claude_meter(settings, bin_dir, previous_status_line):
    check_shape(settings)
    result = copy.deepcopy(settings)
    hooks = result.get("hooks", {})
    for event_name in list(hooks):
        remaining = without_our_hooks(hooks[event_name], bin_dir)
        if remaining == hooks[event_name]:
            continue
        if remaining:
            hooks[event_name] = remaining
        else:
            del hooks[event_name]
    if not hooks and settings.get("hooks"):
        del result["hooks"]

    # Leave the status line alone if the user has since chosen another one.
    if has_our_status_line(result, bin_dir):
        if previous_status_line:
            result["statusLine"] = previous_status_line
        else:
            del result["statusLine"]
    return result
