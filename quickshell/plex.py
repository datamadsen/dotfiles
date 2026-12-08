#!/usr/bin/env python3
"""The Plex library for the launcher (Launcher.qml): the TV shows and films
of the Plex server, so that typing a title finds it and Enter opens it in the
Plex app.

plex.py sync [--force]   fetch the library and the posters into
                         ~/.cache/quickshell-plex (library.json, posters/);
                         skipped when that is less than ten minutes old
plex.py open KEY         open that show or film in the Plex app window

The server is asked with a token, kept outside the dotfiles and never written
anywhere else:

  ~/.config/plex/token    the X-Plex-Token
  ~/.config/plex/server   the server's address, if it is not the one below

Without a token nothing is listed and the launcher is as it was.
"""
import json
import os
import subprocess
import sys
import time
import urllib.parse
import urllib.request
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

HOME = Path.home()
CONFIG = Path(os.environ.get("XDG_CONFIG_HOME") or HOME / ".config") / "plex"
CACHE = Path(os.environ.get("XDG_CACHE_HOME") or HOME / ".cache") / "quickshell-plex"
LIBRARY = CACHE / "library.json"
POSTERS = CACHE / "posters"
SERVER = "https://plex.tail974f0d.ts.net"
FRESH = 10 * 60


def server():
    try:
        return (CONFIG / "server").read_text().strip().rstrip("/") or SERVER
    except OSError:
        return SERVER


def token():
    try:
        return (CONFIG / "token").read_text().strip()
    except OSError:
        return ""


def ask(path, raw=False):
    req = urllib.request.Request(server() + path, headers={"Accept": "application/json", "X-Plex-Token": token()})
    with urllib.request.urlopen(req, timeout=15) as answer:
        data = answer.read()
    return data if raw else json.loads(data)["MediaContainer"]


def poster(item):
    """Fetch an item's poster, scaled down by the server; the path, or "" when there is none."""
    thumb = item.get("thumb")
    if not thumb:
        return ""
    # the thumb's address changes when the picture does, so it names the file
    path = POSTERS / (item["ratingKey"] + "-" + thumb.rsplit("/", 1)[-1] + ".jpg")
    if not path.exists():
        try:
            query = urllib.parse.urlencode({"width": 400, "height": 600, "minSize": 1, "url": thumb})
            path.write_bytes(ask("/photo/:/transcode?" + query, raw=True))
        except OSError:
            return ""
    return str(path)


def describe(item):
    if item["type"] == "movie":
        parts = ["Film", str(item.get("year") or "")]
        if item.get("viewOffset"):
            parts.append("started")
        elif item.get("viewCount"):
            parts.append("seen")
    else:
        seasons, left = item.get("childCount") or 0, (item.get("leafCount") or 0) - (item.get("viewedLeafCount") or 0)
        parts = ["TV show", "%d season%s" % (seasons, "" if seasons == 1 else "s")]
        parts.append("%d to watch" % left if left else "all seen")
    return " · ".join(p for p in parts if p)


def sync(force):
    if not token():
        return
    if not force and LIBRARY.exists() and time.time() - LIBRARY.stat().st_mtime < FRESH:
        return
    POSTERS.mkdir(parents=True, exist_ok=True)
    machine = ask("/identity")["machineIdentifier"]
    found = []
    for section in ask("/library/sections").get("Directory", []):
        if section["type"] in ("show", "movie"):
            found += ask("/library/sections/%s/all" % section["key"]).get("Metadata", [])
    with ThreadPoolExecutor(8) as pool:
        posters = list(pool.map(poster, found))
    items = [{
        "key": item["ratingKey"],
        "title": item["title"],
        "kind": item["type"],
        "detail": describe(item),
        "summary": item.get("summary", ""),
        "poster": picture,
        "seen": item.get("lastViewedAt", 0),
    } for item, picture in zip(found, posters)]
    fresh = LIBRARY.with_suffix(".new")
    fresh.write_text(json.dumps({"machine": machine, "items": items}))
    fresh.replace(LIBRARY)
    # posters of things that are gone, or that have a new picture
    kept = set(posters)
    for old in POSTERS.iterdir():
        if str(old) not in kept:
            old.unlink()


def open_item(key):
    machine = json.loads(LIBRARY.read_text())["machine"]
    url = "%s/web/index.html#!/server/%s/details?key=%s" % (server(), machine, urllib.parse.quote("/library/metadata/" + key, safe=""))
    # A Plex window that is open is closed first: the app cannot be told to
    # go somewhere, and two of them would play over each other.
    clients = json.loads(subprocess.run(["hyprctl", "-j", "clients"], capture_output=True, text=True).stdout or "[]")
    host = urllib.parse.urlparse(server()).hostname or ""
    for client in clients:
        if client["class"].startswith("brave-" + host + "__"):
            subprocess.run(["hyprctl", "dispatch", 'hl.dsp.window.close({ window = "address:%s" })' % client["address"]],
                           capture_output=True)
    # as arch/applications/Plex.desktop starts it, so the window rules know it
    subprocess.Popen(["brave", "--new-window", "--ozone-platform=wayland", "--app=" + url, "--name=Plex", "--class=Plex"],
                     start_new_session=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)


def main():
    if len(sys.argv) >= 2 and sys.argv[1] == "sync":
        sync("--force" in sys.argv)
    elif len(sys.argv) == 3 and sys.argv[1] == "open":
        open_item(sys.argv[2])
    else:
        sys.exit(__doc__)


if __name__ == "__main__":
    main()
