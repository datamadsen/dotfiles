#!/usr/bin/env bash
# What the app store runs in a terminal: store.sh install|remove <package>.
# yay (or paru) does the work and asks before it changes anything; without
# an AUR helper it is pacman, for the packages of the repositories.
action=$1
package=$2

if [[ ! $package =~ ^[A-Za-z0-9@_+][A-Za-z0-9@._+-]*$ ]]; then
    echo "Not a package name: $package"
    read -rsn1
    exit 1
fi

case $action in
    install) flags=(-S);   title="Installing $package" ;;
    remove)  flags=(-Rns); title="Removing $package" ;;
    *) echo "usage: store.sh install|remove <package>"; exit 2 ;;
esac

printf '\033[1m%s\033[0m\n\n' "$title"
helper=$(command -v yay || command -v paru)
if [[ -n $helper ]]; then
    "$helper" "${flags[@]}" "$package"
else
    sudo pacman "${flags[@]}" "$package"
fi
status=$?

echo
if ((status == 0)); then
    echo "Done. Press a key to close."
else
    echo "That did not go through (exit $status). Press a key to close."
fi
read -rsn1
