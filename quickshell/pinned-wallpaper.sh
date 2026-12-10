#!/bin/sh
# Pin a wallpaper: it stays on the desktop when the theme changes, until it is
# unpinned. Choosing another wallpaper while one is pinned moves the pin to it.
#
#   pinned-wallpaper.sh pin | unpin | toggle | status
#
# It is also a farv script, run from ~/.config/farv/themes (setup.sh), and
# farv tells the two cases apart by the arguments it gives:
#   - with a theme's four arguments, after "farv use" or "farv reload" has put
#     the theme's first wallpaper back: the pinned one is made current again.
#     User scripts run before farv's own, so swaybg-wallpaper.sh then shows it.
#   - with none, after "farv background set/next/prev" (farv runs every script
#     with "wallpaper" in its name): the pin follows to the new wallpaper.
conf="${XDG_CONFIG_HOME:-$HOME/.config}/farv"
pin="$conf/pinned-background"          # a link to the pinned picture
cur="$conf/current/backgrounds"

pin_current() {
    src=$(readlink -f "$cur/current-background") && [ -f "$src" ] && ln -sfn "$src" "$pin"
}

# make the pinned picture the current one; farv's wallpaper script shows it
restore() {
    src=$(readlink -f "$pin") && [ -f "$src" ] || return 1
    mkdir -p "$cur"
    name=""
    for f in "$cur"/*; do
        [ "$(basename "$f")" = current-background ] && continue
        if [ "$(readlink -f "$f")" = "$src" ]; then
            name=$(basename "$f")
            break
        fi
    done
    if [ -z "$name" ]; then
        name=$(basename "$src")
        [ -e "$cur/$name" ] && name="pinned-$name"   # the theme has another of that name
        ln -sfn "$src" "$cur/$name"
    fi
    ln -sfn "$name" "$cur/current-background"
}

case "${1:-}" in
    pin)    pin_current ;;
    unpin)  rm -f "$pin" ;;
    toggle) if [ -L "$pin" ]; then rm -f "$pin"; else pin_current; fi ;;
    status) [ -L "$pin" ] && readlink "$pin" ;;
    "")     [ -L "$pin" ] && pin_current; exit 0 ;;
    *)      [ -L "$pin" ] && restore; exit 0 ;;
esac
