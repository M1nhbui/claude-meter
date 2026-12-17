"""Read, compare, back up, and replace the settings file."""

import argparse
import difflib
import hashlib
import json
import os
import shutil
import sys
import time
from pathlib import Path

from settings_merge import SettingsError

DEFAULT_STATE_DIR = Path.home() / "Library" / "Application Support" / "ClaudeMeter"
DEFAULT_SETTINGS = Path.home() / ".claude" / "settings.json"


def parse_arguments(description):
    parser = argparse.ArgumentParser(description=description)
    parser.add_argument("--settings", type=Path, default=DEFAULT_SETTINGS)
    parser.add_argument("--state-dir", type=Path, default=DEFAULT_STATE_DIR)
    parser.add_argument(
        "--apply",
        metavar="DIFF_ID",
        help="make the change, only if the diff still has this id",
    )
    parser.add_argument(
        "--ask",
        action="store_true",
        help="show the diff, then ask before making the change",
    )
    arguments = parser.parse_args()
    # Follow a symlink, so that replacing the file keeps the link.
    arguments.settings = arguments.settings.expanduser().resolve()
    arguments.state_dir = arguments.state_dir.expanduser().resolve()
    return arguments


def read_settings(path):
    """Return the raw text and the parsed settings. A missing file is empty."""
    if not path.exists():
        return "", {}
    text = path.read_text(encoding="utf-8")
    try:
        return text, json.loads(text)
    except ValueError as error:
        raise SettingsError(f"{path} is not valid JSON: {error}")


def format_settings(old_text, old_settings, new_settings):
    """Return the new file text. No change in content means no change in text."""
    if new_settings == old_settings:
        return old_text
    new_text = json.dumps(new_settings, indent=2, ensure_ascii=False)
    if not old_text or old_text.endswith("\n"):
        new_text += "\n"
    return new_text


def make_diff(path, old_text, new_text):
    lines = difflib.unified_diff(
        old_text.splitlines(),
        new_text.splitlines(),
        fromfile=f"{path} (now)",
        tofile=f"{path} (after)",
        lineterm="",
    )
    return "\n".join(lines)


def make_diff_id(old_text, new_text):
    """Identify one exact change, so only an approved change is applied."""
    content = json.dumps([old_text, new_text]).encode()
    return hashlib.sha256(content).hexdigest()[:12]


def show_diff(path, old_text, new_text):
    """Print the diff and its id. Return the id."""
    diff = make_diff(path, old_text, new_text)
    diff_id = make_diff_id(old_text, new_text)
    print(diff or f"No change needed in {path}")
    print(f"\nDiff id: {diff_id}")
    return diff_id


def ask_for_approval():
    """Return True only for a clear yes. No terminal input means no."""
    try:
        answer = input("\nMake this change? Type yes to continue: ")
    except EOFError:
        answer = ""
    if answer.strip().lower() == "yes":
        return True
    print("\nThe settings were not changed.")
    return False


def is_approved(arguments, diff_id, has_change):
    """Return False for a dry run. Stop if a different diff was approved."""
    if arguments.ask:
        # Without a change to the settings there is nothing to ask about.
        return ask_for_approval() if has_change else True
    if arguments.apply is None:
        print("Dry run: nothing was changed.")
        print(f"To make this change, run again with: --apply {diff_id}")
        return False
    if arguments.apply != diff_id:
        raise SettingsError("the diff is not the approved one, nothing was changed")
    return True


def replace_settings(path, old_text, new_text):
    """Back up the settings, then replace them in one step."""
    if new_text == old_text:
        return
    current_text, _ = read_settings(path)
    if current_text != old_text:
        raise SettingsError("settings changed while running, nothing was changed")

    path.parent.mkdir(parents=True, exist_ok=True)
    temporary_path = path.with_name(path.name + ".claude-meter.tmp")
    temporary_path.write_text(new_text, encoding="utf-8")
    if path.exists():
        backup_path = make_backup_path(path)
        shutil.copy2(path, backup_path)
        shutil.copymode(path, temporary_path)
        print(f"Backup: {backup_path}")
    os.replace(temporary_path, path)
    print(f"Updated: {path}")


def make_backup_path(path):
    """Return an unused name, so an older backup is never overwritten."""
    timestamp = time.strftime("%Y%m%d-%H%M%S")
    base_name = f"{path.name}.claude-meter-backup-{timestamp}"
    backup_path = path.with_name(base_name)
    counter = 2
    while backup_path.exists():
        backup_path = path.with_name(f"{base_name}-{counter}")
        counter += 1
    return backup_path


def run_safely(main):
    try:
        main()
    except (SettingsError, OSError) as error:
        sys.exit(f"Error: {error}")
