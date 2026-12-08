#!/bin/bash

# Trackpad device name (found via: hyprctl devices)
TRACKPAD="uniw0001:00-093a:0255-touchpad"

# State file to track current state
STATE_FILE="/tmp/trackpad_state"
CURSOR_POS_FILE="/tmp/trackpad_cursor_pos"

# Move the cursor via the Lua dispatcher (Hyprland >= 0.55 with a .lua config)
move_cursor() {
    hyprctl dispatch "hl.dsp.cursor.move({ x = $1, y = $2 })" > /dev/null
}

# Get current state (default to enabled if file doesn't exist)
if [ -f "$STATE_FILE" ]; then
    current_state=$(cat "$STATE_FILE")
else
    current_state="true"
fi

# Handle explicit enable/disable arguments (for scripting)
case "$1" in
    enable)
        [ "$current_state" = "true" ] && exit 0
        new_state="true"
        if [ -f "$CURSOR_POS_FILE" ]; then
            saved_pos=$(cat "$CURSOR_POS_FILE" | tr -d ',' | awk '{print $1, $2}')
            move_cursor $saved_pos
        fi
        ;;
    disable)
        [ "$current_state" = "false" ] && exit 0
        new_state="false"
        hyprctl cursorpos > "$CURSOR_POS_FILE"
        move_cursor 10000 10000
        ;;
    *)
        # Toggle behavior (original)
        if [ "$current_state" = "true" ]; then
            new_state="false"
            notify-send -e -u normal -t 800 -h string:x-canonical-private-synchronous:trackpad "Trackpad" "Disabled"
            hyprctl cursorpos > "$CURSOR_POS_FILE"
            move_cursor 10000 10000
        else
            new_state="true"
            notify-send -e -u normal -t 800 -h string:x-canonical-private-synchronous:trackpad "Trackpad" "Enabled"
            if [ -f "$CURSOR_POS_FILE" ]; then
                saved_pos=$(cat "$CURSOR_POS_FILE" | tr -d ',' | awk '{print $1, $2}')
                move_cursor $saved_pos
            fi
        fi
        ;;
esac

# Apply the new state. With a Lua config "hyprctl keyword" is gone: the device
# is set through hl.device instead. hyprland.lua reads the state file too, so
# the trackpad stays off over a reload of the configuration.
hyprctl eval "hl.device({ name = \"$TRACKPAD\", enabled = $new_state })" > /dev/null

# With the trackpad off the pointer is not drawn at all, and stays parked where
# it was put: otherwise it turns up in every window that gets the focus.
[ "$new_state" = "true" ] && hidden=false || hidden=true
hyprctl eval "hl.config({ cursor = { invisible = $hidden, no_warps = $hidden } })" > /dev/null

# Save the new state
echo "$new_state" > "$STATE_FILE"
