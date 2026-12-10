#!/usr/bin/env python3
"""List the farv themes for the Quickshell theme picker.

Prints one JSON object: every theme with its category, the palette from its
waybar.css, and its wallpapers, plus which theme and wallpaper are current and
where the small copies of the wallpapers are. "themes.py thumbs" makes the
small copies that are missing (the wallpaper chooser shows 200 at a time).
"""
import hashlib
import json
import os
import re
import subprocess
import sys
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

THEME_DIRS = [Path("~/.config/farv/themes").expanduser(), Path("/usr/share/farv/themes")]
CURRENT = Path("~/.config/farv/current").expanduser()
IMAGES = {".png", ".jpg", ".jpeg", ".webp"}
THUMBS = Path(os.environ.get("XDG_CACHE_HOME", "~/.cache")).expanduser() / "quickshell-wallpapers"


def run(cmd):
    try:
        return subprocess.run(cmd, capture_output=True, text=True, timeout=10).stdout
    except (OSError, subprocess.TimeoutExpired):
        return ""


def named(text):
    """[(name, category)] from farv's "name (dark system theme)" lines; one
    with files of the user's own reads "name (customized dark system theme)"."""
    return re.findall(r"^\s*(\S+)\s+\((?:\w+ )*?(light|dark)\b", text, re.M)


def theme(name, category, is_current):
    colors, backgrounds = {}, {}
    for base in reversed(THEME_DIRS):  # user files win over system ones
        folder = base / category / name
        try:
            colors.update(re.findall(r"@define-color\s+(\S+)\s+(#[0-9a-fA-F]{6,8})", (folder / "waybar.css").read_text()))
        except OSError:
            pass
        if (folder / "backgrounds").is_dir():
            for f in (folder / "backgrounds").iterdir():
                if f.suffix.lower() in IMAGES:
                    backgrounds[f.name] = str(f)
    return {
        "name": name,
        "category": category,
        "current": is_current,
        "colors": {k: colors[k] for k in ("base", "text", "surface", "muted", "border") if k in colors},
        "backgrounds": [backgrounds[k] for k in sorted(backgrounds)],
    }


def thumb(path):
    """Where the small copy of a wallpaper is kept (made by "themes.py thumbs").
    The name follows the picture itself, so a changed file gets a new one."""
    try:
        real = os.path.realpath(path)
        st = os.stat(real)
    except OSError:
        return None
    key = hashlib.sha1(f"{real}\0{st.st_mtime_ns}\0{st.st_size}".encode()).hexdigest()
    return THUMBS / (key + ".jpg")


def make_thumbs(paths):
    """Make the small copies that are missing; prints how many were made."""
    todo = {}
    for path in paths:
        out = thumb(path)
        if out and not out.exists():
            todo[out] = path
    THUMBS.mkdir(parents=True, exist_ok=True)

    def make(item):
        out, path = item
        tmp = out.with_suffix(".part.jpg")
        done = subprocess.run(["magick", path + "[0]", "-thumbnail", "352x220^", "-gravity", "center",
                               "-extent", "352x220", "-quality", "82", str(tmp)], capture_output=True)
        if done.returncode == 0:
            tmp.replace(out)
            return 1
        tmp.unlink(missing_ok=True)
        return 0

    with ThreadPoolExecutor(max_workers=max(2, (os.cpu_count() or 4) // 2)) as pool:
        made = sum(pool.map(make, todo.items()))
    # small copies of pictures that are gone
    keep = {thumb(p) for p in paths}
    for old in THUMBS.glob("*.jpg"):
        if old not in keep:
            old.unlink(missing_ok=True)
    print(made)


def main():
    current = named(run(["farv", "current", "-v"]))
    current_name = current[0][0] if current else ""
    try:
        background = os.path.basename(os.readlink(CURRENT / "backgrounds/current-background"))
    except OSError:
        background = ""
    themes = [theme(name, category, name == current_name) for name, category in named(run(["farv", "list", "-v"]))]
    themes.sort(key=lambda t: (t["category"] != "dark", t["name"]))
    paths = [p for t in themes for p in t["backgrounds"]]
    if sys.argv[1:] == ["thumbs"]:
        make_thumbs(paths)
        return
    # the small copies there are: wallpaper -> its small copy
    thumbs = {p: str(t) for p in paths if (t := thumb(p)) and t.exists()}
    # the listed pictures that are the pinned one (see pinned-wallpaper.sh)
    try:
        pin = os.path.realpath(os.readlink(CURRENT.parent / "pinned-background"))
        pinned = [p for p in paths if os.path.realpath(p) == pin]
    except OSError:
        pinned = []
    print(json.dumps({"themes": themes, "background": background, "thumbs": thumbs, "pinned": pinned}))


if __name__ == "__main__":
    main()
