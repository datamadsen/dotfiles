#!/usr/bin/env python3
"""Find folders and files under the home folder by name, for the launcher.

  files.py find WORDS...   one line of JSON: {"query": ..., "items": [...]}

The first word has to be in the name itself, the others anywhere in the path
("invoice 2024" finds invoice.pdf in a folder called 2024). fd does the
walking, so hidden files and what a .gitignore leaves out are not found.
The best few come back: a name that is or begins with what was typed first,
then what lies nearest the home folder and what changed lately.
"""

import json
import os
import subprocess
import sys
import time
from pathlib import Path

HOME = Path.home()
KEEP = 8
SKIP = ["node_modules", "__pycache__", "target", "build", "dist", "venv", "site-packages", "go/pkg", "snap"]
PICTURES = {".png", ".jpg", ".jpeg", ".webp", ".gif", ".bmp", ".svg", ".avif"}
KINDS = {
    "picture": PICTURES,
    "pdf": {".pdf"},
    "video": {".mkv", ".mp4", ".webm", ".mov", ".avi"},
    "sound": {".mp3", ".flac", ".ogg", ".opus", ".wav", ".m4a"},
}


def quality(word, name):
    stem = name.rsplit(".", 1)[0] if "." in name[1:] else name
    if name == word or stem == word:
        return 100
    at = name.find(word)
    if at == 0:
        return 85
    if at > 0 and not name[at - 1].isalnum():
        return 65
    return 45


def find(words):
    if not words or len(words[0]) < 2:
        return []
    command = ["fd", "--color", "never", "--type", "f", "--type", "d", "--ignore-case", "--fixed-strings",
               "--max-results", "20000"]
    for name in SKIP:
        command += ["--exclude", name]
    try:
        out = subprocess.run(command + ["--", words[0], str(HOME)], capture_output=True, text=True, timeout=4).stdout
    except (OSError, subprocess.TimeoutExpired):
        return []

    now = time.time()
    found = []
    for line in out.splitlines():
        folder = line.endswith("/")
        path = line.rstrip("/")
        lower = path.lower()
        if any(word not in lower for word in words[1:]):
            continue
        name = os.path.basename(path)
        depth = path.count("/") - str(HOME).count("/")
        score = quality(words[0], name.lower()) - 3 * depth - min(12, len(name) / 4) + (4 if folder else 0)
        found.append((score, path, name, folder))

    # the changed-lately bonus needs a stat: only for the ones in the running
    found.sort(key=lambda f: -f[0])
    best = []
    for score, path, name, folder in found[:200]:
        try:
            changed = os.stat(path).st_mtime
        except OSError:
            continue
        age = (now - changed) / 86400
        best.append((score + (12 if age < 7 else 7 if age < 30 else 3 if age < 365 else 0), path, name, folder, changed))
    best.sort(key=lambda f: -f[0])

    items = []
    for score, path, name, folder, changed in best[:KEEP]:
        ext = os.path.splitext(name)[1].lower()
        kind = "folder" if folder else next((k for k, exts in KINDS.items() if ext in exts), "file")
        parent = os.path.dirname(path)
        items.append({
            "path": path,
            "name": name,
            "where": "~" + parent[len(str(HOME)):] if parent.startswith(str(HOME)) else parent,
            "kind": kind,
            "changed": time.strftime("%-d %b %Y", time.localtime(changed)),
            "score": quality(words[0], name.lower()),
        })
    return items


def main():
    if len(sys.argv) < 2 or sys.argv[1] != "find":
        sys.exit(__doc__)
    query = " ".join(sys.argv[2:])
    print(json.dumps({"query": query, "items": find(query.lower().split())}))


if __name__ == "__main__":
    main()
