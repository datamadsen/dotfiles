#!/usr/bin/env python3
"""Waybar headphones module: a one-click connect button for paired headphones.

Shows an icon only while the headphones are switched on and in range but not
connected to this machine; hidden when they are connected (the audio module
covers that) or absent.

Presence is detected by paging the headphones with an HCI Remote Name Request,
the same thing `hcitool name` does. It needs no root, and it is the only way to
see a paired classic-Bluetooth device that is not in pairing mode.

  headphones.py            print the waybar JSON line (polled by waybar)
  headphones.py --connect  connect, then refresh the module (click)
"""
import json
import os
import re
import socket
import struct
import subprocess
import sys
import time

ADDR = "88:C9:E8:74:B5:7E"
NAME = "WH-1000XM4"
ICON = "\U000F0970"  # headphones-bluetooth
SIGNAL = 9           # waybar "signal" number of the custom/headphones module
PROBE_SECONDS = 6    # the XM4 answers in about 3 s; the controller gives up at 5.12 s

# exists while --connect is running, so the bar can show "connecting"
FLAG = os.path.join(os.environ.get("XDG_RUNTIME_DIR", "/tmp"), "waybar-headphones-connecting")
FLAG_MAX_AGE = 30    # ignore a flag left behind by a killed --connect

EVT_REMOTE_NAME_COMPLETE = 0x07
OP_REMOTE_NAME_REQ = 0x0419
OP_REMOTE_NAME_REQ_CANCEL = 0x041A


def run(cmd, timeout=20):
    try:
        return subprocess.run(cmd, capture_output=True, text=True, timeout=timeout)
    except (OSError, subprocess.TimeoutExpired):
        return None


def connected():
    r = run(["bluetoothctl", "info", ADDR], timeout=5)
    return bool(r) and "Connected: yes" in r.stdout


BDADDR = bytes.fromhex(ADDR.replace(":", ""))[::-1]


def hci_socket():
    s = socket.socket(socket.AF_BLUETOOTH, socket.SOCK_RAW, socket.BTPROTO_HCI)
    s.bind((0,))
    events = 1 << EVT_REMOTE_NAME_COMPLETE
    s.setsockopt(socket.SOL_HCI, socket.HCI_FILTER, struct.pack("<IIIH2x", 1 << 4, events, 0, 0))
    return s


def cancel_probe(s=None):
    """Stop a presence check that is still paging, so the radio is free."""
    try:
        s = s or hci_socket()
        s.send(struct.pack("<BHB", 1, OP_REMOTE_NAME_REQ_CANCEL, 6) + BDADDR)
    except OSError:
        pass


def in_range():
    """Page the headphones; True if they answer."""
    bdaddr = BDADDR
    try:
        s = hci_socket()
        # page scan repetition mode R2, reserved, no clock offset
        s.send(struct.pack("<BHB", 1, OP_REMOTE_NAME_REQ, 10) + bdaddr + bytes([2, 0, 0, 0]))
        deadline = time.monotonic() + PROBE_SECONDS
        while (left := deadline - time.monotonic()) > 0:
            s.settimeout(left)
            ev = s.recv(260)
            # a refused request (another one already running) is fine: its
            # result is delivered here too
            if ev[1] == EVT_REMOTE_NAME_COMPLETE and ev[4:10] == bdaddr:
                return ev[3] == 0
    except socket.timeout:
        cancel_probe(s)
    except OSError:
        pass
    return False


def connecting():
    try:
        return time.time() - os.stat(FLAG).st_mtime < FLAG_MAX_AGE
    except OSError:
        return False


def refresh():
    run(["pkill", f"-RTMIN+{SIGNAL}", "-x", "waybar"])


def status():
    if connecting():
        out = {"text": ICON, "class": "connecting", "tooltip": f"Connecting to {NAME}…"}
    elif not connected() and in_range():
        out = {"text": ICON, "class": "available", "tooltip": f"{NAME} is on but not connected\nclick to connect"}
    else:
        out = {"text": "", "class": "hidden", "tooltip": ""}
    print(json.dumps(out))


REASONS = [  # (pattern in the bluetoothctl output, what to tell the user)
    (r"page-timeout|Host is down", "They did not answer. Are they still on and in range?"),
    (r"InProgress|already in progress|busy", "Bluetooth was busy with something else. Try again."),
    (r"NotReady|not powered", "Bluetooth is turned off on this machine."),
    (r"not available", "They are no longer paired with this machine."),
    (r"refused|profile-unavailable", "The headphones refused. They may be busy with another device."),
    (r"AuthenticationFailed|key-missing", "Pairing is out of date. Pair them again."),
]


def try_connect():
    """Returns None on success, else a sentence saying why it failed."""
    r = run(["bluetoothctl", "connect", ADDR])
    if r is None:
        return "Timed out waiting for Bluetooth."
    if r.returncode == 0:
        return None
    out = re.sub(r"\x1b\[[0-9;]*m", "", r.stdout + r.stderr)
    for pattern, reason in REASONS:
        if re.search(pattern, out, re.I):
            return reason
    m = re.search(r"Failed to connect: (.+)", out) or re.search(r"(Device .+)", out)
    return m.group(1).strip() if m else "bluetoothctl gave no reason."


def connect():
    if connecting():
        return  # a second click while the first is still working
    open(FLAG, "w").close()
    refresh()
    try:
        # a presence check may be paging right now, which makes the connect
        # fail with "already in progress": stop it, and retry once if needed
        cancel_probe()
        reason = try_connect()
        if reason and not connected():
            time.sleep(2)
            cancel_probe()
            reason = try_connect()
    finally:
        os.unlink(FLAG)
    if reason and not connected():
        run(["notify-send", "-a", "Bluetooth", f"Could not connect to {NAME}", reason])
    refresh()


if __name__ == "__main__":
    if "--connect" in sys.argv[1:]:
        connect()
    else:
        status()
