"""Uninstall Claude Meter. Shows the settings diff and changes nothing by default."""

import json
import shutil

from settings_file import (
    format_settings,
    is_approved,
    parse_arguments,
    read_settings,
    replace_settings,
    run_safely,
    show_diff,
)
from settings_merge import SettingsError, has_our_status_line, remove_claude_meter


def read_previous_status_line(state_dir):
    path = state_dir / "install.json"
    try:
        info = json.loads(path.read_text(encoding="utf-8"))
        return info["previous_status_line"]
    except (OSError, ValueError, KeyError, TypeError):
        raise SettingsError(
            f"cannot read {path}, so your earlier status line is unknown. "
            "Remove the statusLine entry by hand, then run this again"
        )


def main():
    arguments = parse_arguments(__doc__)
    bin_dir = arguments.state_dir / "bin"
    old_text, settings = read_settings(arguments.settings)
    previous = None
    if isinstance(settings, dict) and has_our_status_line(settings, bin_dir):
        previous = read_previous_status_line(arguments.state_dir)
    new_settings = remove_claude_meter(settings, bin_dir, previous)
    new_text = format_settings(old_text, settings, new_settings)

    diff_id = show_diff(arguments.settings, old_text, new_text)
    if not is_approved(arguments, diff_id, new_text != old_text):
        return
    # Stop using the scripts before deleting them.
    replace_settings(arguments.settings, old_text, new_text)
    shutil.rmtree(bin_dir, ignore_errors=True)
    (arguments.state_dir / "install.json").unlink(missing_ok=True)
    print(f"Saved limits and sessions were kept in: {arguments.state_dir}")


if __name__ == "__main__":
    run_safely(main)
