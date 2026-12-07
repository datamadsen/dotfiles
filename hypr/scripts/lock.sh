#!/usr/bin/env bash
# hypridle lock_cmd: lock the screen.
#
# The Quickshell bar draws the lock screen when it is running; without it
# (or when it does not answer) hyprlock does the job as before.
if quickshell ipc -p ~/dotfiles/quickshell-trial call lock lock >/dev/null 2>&1; then
    exit 0
fi
pidof hyprlock >/dev/null || exec hyprlock   # not a second one on top of the first
