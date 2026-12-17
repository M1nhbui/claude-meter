#!/bin/sh
# Quit Claude Meter if it is running, and wait until it is gone.
# -x matches the exact process name, so other Claude apps are never touched.

pkill -x -U "$(id -u)" ClaudeMeter || exit 0
for attempt in 1 2 3 4 5 6 7 8 9 10; do
    pgrep -x -U "$(id -u)" ClaudeMeter >/dev/null || exit 0
    sleep 0.3
done
echo "Claude Meter did not quit. Quit it from its dropdown and try again." >&2
exit 1
