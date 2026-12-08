#!/usr/bin/env bash
# The entries of the Quickshell bar's system panel: quick toggles (with live
# state), status lines that double as shortcuts, and the power actions last.
# Prints "section<TAB>label<TAB>command" per entry; --list prints the labels.

WB=~/dotfiles/quickshell/modules
SC=~/.config/hypr/scripts

labels=()
declare -A actions sections
section=toggle
add() { labels+=("$1"); actions["$1"]="$2"; sections["$1"]=$section; }

# ---------------------------------------------------------------- hardware
# The same script serves the laptop and the desktop: laptop-only entries are
# gated on the hardware being present (sysfs / Hyprland / logind), not hostname.
has_battery=false;  [ -d /sys/class/power_supply/BAT0 ] && has_battery=true
has_touchpad=false; hyprctl devices -j 2>/dev/null | grep -qi '"name": *"[^"]*touchpad' && has_touchpad=true
has_bluetooth=false; [ -n "$(ls -A /sys/class/bluetooth 2>/dev/null)" ] && has_bluetooth=true
has_wifi=false;     compgen -G '/sys/class/net/*/wireless' >/dev/null && has_wifi=true
logind_can() { [ "$(busctl --system call org.freedesktop.login1 /org/freedesktop/login1 org.freedesktop.login1.Manager "$1" 2>/dev/null)" = 's "yes"' ]; }

# ---------------------------------------------------------------- toggles
if "$WB/caffeine.sh" active; then
    add "󰅶 Caffeine on"            "$WB/caffeine.sh off"
else
    add "󰛊 Caffeine off"           "$WB/caffeine.sh on"
fi

# Do not disturb is Quickshell's: it shows the notifications.
QS="quickshell ipc -p $HOME/dotfiles/quickshell call notifications"
dnd=$(timeout 1 $QS dndState 2>/dev/null)
toggle_dnd="$QS dnd"
if [ "$dnd" = "true" ]; then
    add "󰂛 Do not disturb on"      "$toggle_dnd"
elif [ "$dnd" = "false" ]; then
    add "󰂚 Do not disturb off"     "$toggle_dnd"
fi

if ! $has_touchpad; then
    :
elif [ "$(cat /tmp/trackpad_state 2>/dev/null || echo true)" = "true" ]; then
    add "󰟸 Trackpad on"            "$SC/trackpad-toggle.sh"
else
    add "󰟸 Trackpad off"           "$SC/trackpad-toggle.sh"
fi

if mic=$(wpctl get-volume @DEFAULT_AUDIO_SOURCE@ 2>/dev/null); then
    case $mic in
        *MUTED*) add "󰍭 Mic muted"  "wpctl set-mute @DEFAULT_AUDIO_SOURCE@ toggle" ;;
        *)       add "󰍬 Mic on"     "wpctl set-mute @DEFAULT_AUDIO_SOURCE@ toggle" ;;
    esac
fi

if snd=$(wpctl get-volume @DEFAULT_AUDIO_SINK@ 2>/dev/null); then
    case $snd in
        *MUTED*) add "󰝟 Sound muted" "wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle" ;;
        *)       add "󰕾 Sound on"    "wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle" ;;
    esac
fi

# bluetoothctl blocks forever when bluetoothd is not running (no adapter on
# the desktop), so cap it and only offer the toggle when a controller answered.
bt=""; $has_bluetooth && bt=$(timeout 2 bluetoothctl show 2>/dev/null)
if grep -q 'Powered: yes' <<<"$bt"; then
    add "󰂯 Bluetooth on"           "bluetoothctl power off"
elif grep -q 'Powered: no' <<<"$bt"; then
    add "󰂲 Bluetooth off"          "bluetoothctl power on"
fi

section=status
add "󰏘 Theme: $(farv current 2>/dev/null || echo '?')"   "setsid -f $WB/theme.py --pick"

# ---------------------------------------------------------------- status
if $has_battery; then
    add "$("$WB/battery.py" brief 2>/dev/null || echo '󰁹 Battery')"   "setsid -f ghostty --class=TUI.float.info -e bash -c '$WB/battery.py info; read -rsn1'"
fi

netact=":"; $has_wifi && netact="setsid -f ghostty --class=TUI.float -e impala"
dev=$(ip -j route show default 2>/dev/null | python3 -c 'import json,sys; r=json.load(sys.stdin); print(min(r, key=lambda x: x.get("metric",0))["dev"] if r else "")' 2>/dev/null)
if [ -z "$dev" ]; then
    add "󰖪 Offline"                "$netact"
elif [ -d "/sys/class/net/$dev/wireless" ]; then
    ssid=$(iwctl station "$dev" show 2>/dev/null | sed -n 's/^\s*Connected network\s\{2,\}\(.*\S\)\s*$/\1/p')
    add "󰤨 Wi-Fi: ${ssid:-$dev}"   "$netact"
else
    add "󰈀 Ethernet: $dev"         "$netact"
fi

status=$(playerctl status 2>/dev/null)
if [ "$status" = "Playing" ] || [ "$status" = "Paused" ]; then
    track=$(playerctl metadata --format '{{artist}} – {{title}}' 2>/dev/null)
    track=${track#" – "}; track=${track%" – "}
    [ ${#track} -gt 48 ] && track="${track:0:47}…"
    [ "$status" = "Paused" ] && track="$track  󰏤"
    add "󰝚 $track"                 "playerctl play-pause"
fi

# ---------------------------------------------------------------- power
section=power
add "󰌾 Lock"                       "loginctl lock-session"
if logind_can CanSuspendThenHibernate; then
    add "⏾ Suspend"                    "systemctl suspend-then-hibernate"   # s2idle, hibernates after 2h on battery (see arch/hibernation)
elif logind_can CanSuspend; then
    add "⏾ Suspend"                    "systemctl suspend"
fi
if logind_can CanHibernate; then
    add "󰒲 Hibernate"                  "systemctl hibernate"
fi
add "⏼ Reboot"                     "systemctl reboot"
add "⏻ Shutdown"                   "systemctl poweroff"
add "󰍃 Logout"                     "hyprctl dispatch 'hl.dsp.exit()'"

if [ "$1" = "--list" ]; then
    printf '%s\n' "${labels[@]}"
    exit 0
fi

for label in "${labels[@]}"; do
    printf '%s\t%s\t%s\n' "${sections[$label]}" "$label" "${actions[$label]}"
done
