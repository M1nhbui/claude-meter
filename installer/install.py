"""Install Claude Meter. Shows the settings diff and changes nothing by default."""

import json
import shutil
from pathlib import Path

from settings_file import (
    format_settings,
    is_approved,
    parse_arguments,
    read_settings,
    replace_settings,
    run_safely,
    show_diff,
)
from settings_merge import add_claude_meter, has_our_status_line

SOURCE_DIR = Path(__file__).resolve().parent.parent / "scripts"
SCRIPT_NAMES = ["claude_meter_common.py", "statusline.py", "hook.py"]


def copy_scripts(bin_dir):
    """Copy the scripts, so moving or deleting the repo does not break hooks."""
    bin_dir.mkdir(parents=True, exist_ok=True)
    for name in SCRIPT_NAMES:
        shutil.copyfile(SOURCE_DIR / name, bin_dir / name)


def save_previous_status_line(settings, state_dir):
    """Remember the user's own status line. A second install must not lose it."""
    if has_our_status_line(settings, state_dir / "bin"):
        return
    install_info = {"previous_status_line": settings.get("statusLine")}
    text = json.dumps(install_info, indent=2) + "\n"
    (state_dir / "install.json").write_text(text, encoding="utf-8")


def main():
    arguments = parse_arguments(__doc__)
    bin_dir = arguments.state_dir / "bin"
    old_text, settings = read_settings(arguments.settings)
    new_settings = add_claude_meter(settings, bin_dir)
    new_text = format_settings(old_text, settings, new_settings)

    diff_id = show_diff(arguments.settings, old_text, new_text)
    if not is_approved(arguments, diff_id, new_text != old_text):
        return
    # The scripts must exist before the settings point to them.
    copy_scripts(bin_dir)
    save_previous_status_line(settings, arguments.state_dir)
    replace_settings(arguments.settings, old_text, new_text)
    print(f"Scripts: {bin_dir}")


if __name__ == "__main__":
    run_safely(main)
