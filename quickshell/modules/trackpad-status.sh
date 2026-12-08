#!/bin/bash
# The bar's trackpad icon: shown only while the trackpad is off, struck through
# (the class "struck" makes the bar draw the stroke). Stays running
# and prints a line whenever the state changes, so the icon also follows the
# key (hypr/scripts/trackpad-toggle.sh), not just a click on it.

STATE_FILE="/tmp/trackpad_state"
last=""
# the bar's shell that started this: when it goes (the bar reloads), so does this
parent=$PPID

while kill -0 "$parent" 2>/dev/null; do
    # enabled unless the file says otherwise
    state=$(cat "$STATE_FILE" 2>/dev/null)
    [ "$state" = "false" ] || state="true"
    if [ "$state" != "$last" ]; then
        last=$state
        if [ "$state" = "false" ]; then
            echo '{"text": "󰟸", "tooltip": "Trackpad disabled", "class": ["disabled", "struck"]}'
        else
            echo '{"text": "", "tooltip": "Trackpad enabled", "class": "enabled"}'
        fi
    fi
    sleep 1
done
