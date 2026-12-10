#!/bin/sh
# Finishes a screenshot for Screenshot.qml: cuts the chosen part out of the
# frozen picture of the screen and does what was asked with it.
#   shot.sh <frozen picture> <x> <y> <width> <height> <copy|edit|html>
#     copy   save under Pictures/Screenshots, put on the clipboard, say so
#     edit   open in satty to draw on; Escape copies the picture and closes
#     html   open in satty; its copy button gives an <img> tag with the picture inside
src=$1 x=$2 y=$3 w=$4 h=$5 then=$6

# the still of the whole screen is not kept
cut() {
    magick "$src" -crop "${w}x${h}+${x}+${y}" +repage "$1"
    status=$?
    rm -f "$src"
    return $status
}

case $then in
copy)
    dir="$(xdg-user-dir PICTURES 2>/dev/null || echo "$HOME/Pictures")/Screenshots"
    mkdir -p "$dir"
    out="$dir/$(date +%Y-%m-%d-%H%M%S).png"
    cut "$out" || exit 1
    wl-copy -t image/png <"$out"
    # waits for the notification to be answered or dismissed
    answer=$(notify-send -a Screenshot -i "$out" -A edit=Edit -A folder="Show in folder" \
        "Screenshot copied" "${w} × ${h} · $(basename "$out")")
    case $answer in
    edit) exec satty -f "$out" -o "$out" ;;
    folder) exec xdg-open "$dir" ;;
    esac
    ;;
edit | html)
    out="$(dirname "$src")/edit.png"
    cut "$out" || exit 1
    if [ "$then" = html ]; then
        exec satty -f "$out" --copy-command "$(dirname "$(readlink -f "$0")")/copy-as-html.sh"
    fi
    # Escape means "no markup": it copies the picture as it stands and closes.
    # wl-copy does the copying, so the clipboard outlives the editor.
    exec satty -f "$out" --copy-command wl-copy --actions-on-escape save-to-clipboard,exit
    ;;
esac
