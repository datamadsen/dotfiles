#!/usr/bin/env bash
# Set a machine up with the Quickshell desktop, or bring one over from the old
# waybar / swaync / wofi setup. Safe to run again: every step checks first.
#
#   ~/dotfiles/quickshell/setup.sh                 do it
#   ~/dotfiles/quickshell/setup.sh --check         only report what is missing
#   ~/dotfiles/quickshell/setup.sh --style glass   also pick a farv style
#                                                  (sharp is the old look)
#
# Run it from a terminal inside Hyprland, after `git pull` in ~/dotfiles.
# It asks for sudo twice: to install packages and to install farv.
# What it cannot do is listed at the end.

set -u
DOT="$HOME/dotfiles"
SHELL_DIR="$DOT/quickshell"
FARV_SRC="$HOME/source/farv"
FARV_URL="https://github.com/datamadsen/farv.git"
PACKAGES=(quickshell grim imagemagick satty wtype cliphist wl-clipboard
          playerctl libnotify pacman-contrib brightnessctl swaybg hypridle
          hyprlock python python-gobject gcr-4 ttf-cascadia-mono-nerd archlinux-appstream-data fd)
OLD_PACKAGES=(waybar swaync mako wofi grimblast-git)

check=false
style=""
while [ $# -gt 0 ]; do
    case "$1" in
        --check) check=true ;;
        --style) style="${2:-}"; shift ;;
        *) echo "usage: $0 [--check] [--style <name>]" >&2; exit 1 ;;
    esac
    shift
done

problems=0
say()  { printf '\n== %s\n' "$*"; }
ok()   { printf '   ok       %s\n' "$*"; }
todo() { printf '   MISSING  %s\n' "$*"; problems=$((problems + 1)); }
did()  { printf '   done     %s\n' "$*"; }

# ---------------------------------------------------------------- dotfiles
say "Dotfiles"
if [ -f "$SHELL_DIR/shell.qml" ] && [ -f "$SHELL_DIR/bar.jsonc" ]; then
    ok "$SHELL_DIR is there"
else
    todo "$SHELL_DIR/shell.qml not found: run 'git pull' in $DOT first"
    exit 1
fi
if [ "$(readlink -f "$HOME/.config/hypr")" = "$DOT/hypr" ]; then
    ok "~/.config/hypr points at the dotfiles"
elif $check; then
    todo "~/.config/hypr does not point at $DOT/hypr"
else
    (cd "$DOT/hypr" && ./install.sh) && did "linked ~/.config/hypr" || todo "could not link ~/.config/hypr (see above)"
fi

# ---------------------------------------------------------------- packages
say "Packages"
missing=()
for p in "${PACKAGES[@]}"; do
    pacman -Qq "$p" >/dev/null 2>&1 || missing+=("$p")
done
if [ ${#missing[@]} -eq 0 ]; then
    ok "all installed"
elif $check; then
    todo "not installed: ${missing[*]}"
else
    if command -v yay >/dev/null; then
        yay -S --needed "${missing[@]}"
    else
        sudo pacman -S --needed "${missing[@]}"
    fi && did "installed ${missing[*]}" || todo "installing failed: ${missing[*]}"
fi

# -------------------------------------------------------------------- farv
# The styles (rounded, glass, cut ...) need a farv with the `style` command.
say "farv"
if farv style list --plain >/dev/null 2>&1; then
    ok "farv knows styles"
elif $check; then
    todo "farv is missing or too old (no 'farv style')"
else
    mkdir -p "$(dirname "$FARV_SRC")"
    if [ -d "$FARV_SRC/.git" ]; then
        git -C "$FARV_SRC" pull --ff-only
    else
        git clone "$FARV_URL" "$FARV_SRC"
    fi
    if command -v farv >/dev/null; then
        (cd "$FARV_SRC" && sudo ./reinstall.sh)
    else
        (cd "$FARV_SRC" && sudo ./install.sh)
    fi
    farv style list --plain >/dev/null 2>&1 && did "installed farv" || todo "farv still has no 'style' command"
fi
if [ -n "$style" ] && ! $check; then
    farv style use "$style" && did "style: $style" || todo "farv style use $style failed"
fi
if [ -e "$HOME/.config/farv/current-style/style.conf" ]; then
    ok "style: $(basename "$(readlink -f "$HOME/.config/farv/current-style")")"
else
    ok "no style chosen: the plain square look applies (pick one in the launcher)"
fi

# A pinned wallpaper is put back by a farv script, after each theme change.
# A small file of its own and not a link: farv looks for the scripts to run
# after "farv background set" with "find -type f", which passes links by.
PIN_HOOK="$HOME/.config/farv/themes/pinned-wallpaper.sh"
PIN_BODY="#!/bin/sh
exec \"$SHELL_DIR/pinned-wallpaper.sh\" \"\$@\""
if [ -f "$PIN_HOOK" ] && [ ! -L "$PIN_HOOK" ] && [ -x "$PIN_HOOK" ] && [ "$(cat "$PIN_HOOK")" = "$PIN_BODY" ]; then
    ok "pinned wallpapers survive a theme change"
elif $check; then
    todo "$PIN_HOOK is missing: a pinned wallpaper would not survive a theme change"
else
    mkdir -p "$(dirname "$PIN_HOOK")" && rm -f "$PIN_HOOK" && printf '%s\n' "$PIN_BODY" > "$PIN_HOOK" && chmod +x "$PIN_HOOK" \
        && did "wrote $PIN_HOOK" || todo "could not write $PIN_HOOK"
fi

# ----------------------------------------------------------------- folders
# A folder opened from the launcher (or anywhere) goes to the file manager.
say "Folders"
FILES="org.gnome.Nautilus.desktop"
if [ "$(xdg-mime query default inode/directory 2>/dev/null)" = "$FILES" ]; then
    ok "folders open in Files"
elif ! command -v nautilus >/dev/null; then
    todo "nautilus is not installed: folders open in $(xdg-mime query default inode/directory 2>/dev/null || echo nothing)"
elif $check; then
    todo "folders open in $(xdg-mime query default inode/directory 2>/dev/null || echo nothing), not in Files"
else
    xdg-mime default "$FILES" inode/directory && did "folders open in Files" || todo "setting the default for folders failed"
fi

# ------------------------------------------------------- the old programs
say "Old bar, notification daemons and menus"
stale=("$HOME/.config/waybar" "$HOME/.config/swaync" "$HOME/.config/wofi"
       "$HOME/.config/mako/config" "$HOME/.config/farv/themes/waybar.sh"
       "$HOME/.local/bin/clipboard-manager" "$HOME/.local/bin/smiley-menu")
for l in "${stale[@]}"; do
    [ -L "$l" ] || continue          # only links; real folders are left alone
    if $check; then todo "stale link $l"; else rm "$l" && did "removed link $l"; fi
done
for prog in waybar swaync mako; do
    pgrep -x "$prog" >/dev/null || continue
    if $check; then
        todo "$prog is still running"
    else
        systemctl --user stop "$prog" 2>/dev/null
        pkill -x "$prog"
        did "stopped $prog"
    fi
done
# leftovers of waybar's notification module
if ! $check; then pkill -f 'swaync-client -swb' 2>/dev/null; fi
systemctl --user reset-failed swaync mako 2>/dev/null

# ------------------------------------------------------------------ start
say "Quickshell"
if [ -z "${HYPRLAND_INSTANCE_SIGNATURE:-}" ]; then
    todo "not inside Hyprland: log in to Hyprland and run this again to start the bar"
elif $check; then
    pgrep -x quickshell >/dev/null && ok "running" || todo "not running"
else
    pkill -x quickshell; sleep 1
    hyprctl dispatch "hl.dsp.exec_cmd(\"quickshell -p $SHELL_DIR\")" >/dev/null
    hyprctl reload >/dev/null
    # hypridle reads its config once: restart it for the new script paths
    pkill -x hypridle; sleep 1
    hyprctl dispatch 'hl.dsp.exec_cmd("hypridle")' >/dev/null
    sleep 5
    if quickshell ipc -p "$SHELL_DIR" call notifications dndState >/dev/null 2>&1; then
        did "started, and it answers"
    else
        todo "started but does not answer: see 'quickshell log -p $SHELL_DIR'"
    fi
fi
if [ -n "${HYPRLAND_INSTANCE_SIGNATURE:-}" ]; then
    errors=$(hyprctl configerrors 2>/dev/null | grep -v '^$')
    [ -z "$errors" ] && ok "Hyprland config has no errors" || { todo "Hyprland config errors:"; printf '%s\n' "$errors"; }
    warnings=$(quickshell log -p "$SHELL_DIR" 2>&1 | awk '/Configuration Loaded|Failed to load/{buf=""} {buf=buf"\n"$0} END{print buf}' | grep -E 'WARN|ERROR' | head -8)
    [ -z "$warnings" ] && ok "Quickshell log is clean" || { echo "   Quickshell warnings (not always a problem):"; printf '%s\n' "$warnings"; }
fi

# ------------------------------------------------------------- by hand
say "Left for you"
installed_old=()
for p in "${OLD_PACKAGES[@]}"; do
    real=$(pacman -Qq "$p" 2>/dev/null) && installed_old+=("$real")   # e.g. waybar-git
done
[ ${#installed_old[@]} -gt 0 ] && echo "   - Uninstall what nothing uses any more:
       sudo pacman -Rns ${installed_old[*]}"
[ -f "$HOME/.config/fastmail-calendar/credentials" ] || echo "   - The calendar popup shows your appointments only with Fastmail credentials in
       ~/.config/fastmail-calendar/credentials (copy the file from the other machine by hand)."
echo "   - Wallpapers are not in any repository. To copy them from the laptop:
       rsync -a defiant:.config/farv/themes/ ~/.config/farv/themes/ && farv reload"
echo "   - Keys: Super+Space launcher, Super+V clipboard, Super+, notifications,
       Super+Escape system panel, Print screenshot, Super+L lock."

echo
if [ "$problems" -eq 0 ]; then echo "All good."; else echo "$problems thing(s) need attention (marked MISSING above)."; fi
exit $((problems > 0))
