#!/bin/bash
# systemd sleep hook: make suspend-then-hibernate actually hibernate when its
# timer wakes the machine from s2idle. Installed to
# /usr/lib/systemd/system-sleep/s2h-timer.
#
# systemd-sleep (262) arms a CLOCK_BOOTTIME_ALARM timerfd for HibernateDelaySec,
# suspends, and right after the resume polls that timerfd once without waiting.
# Readable = "the timer woke us, hibernate now"; not readable = "the user woke
# us, stay up". The kernel programs the wake-up into the RTC in whole seconds,
# so the RTC wakes the machine up to a second before the timerfd expires, and
# an s2idle resume is quick enough that the poll comes first. systemd then
# takes its own alarm for a manual wake-up and skips the hibernate (seen
# 2026-12-15: lid closed 21:01:25, woke 21:04:25 with a 3 min delay, no
# hibernate, logind suspended again 30 s later).
#
# The post hooks run before that poll. So: remember the RTC's wake-up counter
# before the suspend, and if it moved, wait until the timerfd has expired. A
# wake-up by lid, key or power button leaves the counter alone and is not
# delayed.
#
# $1 = pre | post        $2 = suspend | hibernate | suspend-then-hibernate | hybrid-sleep
# SYSTEMD_SLEEP_ACTION = the leg being run: suspend, then hibernate
COUNTER=/sys/class/rtc/rtc0/device/power/wakeup_active_count
STATE=/run/sleep-hook-s2h-rtc-wakeups

[ "$2" = suspend-then-hibernate ] && [ "$SYSTEMD_SLEEP_ACTION" = suspend ] || exit 0
[ -r "$COUNTER" ] || exit 0

case "$1" in
    pre)
        cat "$COUNTER" > "$STATE"
        ;;
    post)
        [ -e "$STATE" ] || exit 0
        before=$(cat "$STATE"); rm -f "$STATE"
        if [ "$(cat "$COUNTER")" != "$before" ]; then
            echo "woken by the RTC alarm, waiting 2 s for the hibernate timer to expire"
            sleep 2
        fi
        ;;
esac
exit 0
