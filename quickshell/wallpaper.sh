#!/bin/sh
# Set a wallpaper from any farv theme: wallpaper.sh <picture> <category> <theme>
# where category and theme name the theme in use. farv only sets wallpapers of
# the theme in use, so a picture of another theme is first linked into this
# theme's own folder in ~/.config/farv, and from then on belongs to it too.
src=$(readlink -f "$1") || exit 1
[ -f "$src" ] || exit 1
name=$(basename "$1")
cur="${XDG_CONFIG_HOME:-$HOME/.config}/farv/current/backgrounds"
mine="${XDG_CONFIG_HOME:-$HOME/.config}/farv/themes/$2/$3/backgrounds"

found=""
for f in "$cur"/*; do
    [ "$(basename "$f")" = current-background ] && continue
    if [ "$(readlink -f "$f")" = "$src" ]; then
        found=$(basename "$f")
        break
    fi
done

if [ -z "$found" ]; then
    [ -n "$2" ] && [ -n "$3" ] || exit 1
    # another picture of that name is here already: say where this one is from
    [ -e "$cur/$name" ] && name="$(basename "$(dirname "$(dirname "$src")")")-$name"
    mkdir -p "$mine" && ln -sfn "$src" "$mine/$name" && ln -sfn "$src" "$cur/$name" || exit 1
    found=$name
fi
exec farv background set "$found"
