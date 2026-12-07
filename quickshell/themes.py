#!/usr/bin/env python3
"""List the farv themes for the Quickshell theme picker.

Prints one JSON object: every theme with its category, the palette from its
waybar.css, and its wallpapers, plus which theme and wallpaper are current.
"""
import json
import os
import re
import subprocess
from pathlib import Path

THEME_DIRS = [Path("~/.config/farv/themes").expanduser(), Path("/usr/share/farv/themes")]
CURRENT = Path("~/.config/farv/current").expanduser()
IMAGES = {".png", ".jpg", ".jpeg", ".webp"}


def run(cmd):
    try:
        return subprocess.run(cmd, capture_output=True, text=True, timeout=10).stdout
    except (OSError, subprocess.TimeoutExpired):
        return ""


def named(text):
    """[(name, category)] from farv's "name (dark system theme)" lines."""
    return re.findall(r"^\s*(\S+)\s+\((light|dark)", text, re.M)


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


def main():
    current = named(run(["farv", "current", "-v"]))
    current_name = current[0][0] if current else ""
    try:
        background = os.path.basename(os.readlink(CURRENT / "backgrounds/current-background"))
    except OSError:
        background = ""
    themes = [theme(name, category, name == current_name) for name, category in named(run(["farv", "list", "-v"]))]
    themes.sort(key=lambda t: (t["category"] != "dark", t["name"]))
    print(json.dumps({"themes": themes, "background": background}))


if __name__ == "__main__":
    main()
