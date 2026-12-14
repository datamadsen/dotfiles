# Bringing the desktop (enterprise) up to date

A handover for whoever, person or AI, adopts this desktop environment on the
desktop machine. Everything here was built and tested on the laptop (defiant);
the desktop has not run any of it yet.

## What this is

`~/dotfiles/quickshell` is the whole desktop shell on top of Hyprland: bar,
launcher, notifications, lock screen, Alt-Tab switcher, workspace peek, app
store, theme and wallpaper pickers, clipboard, emoji, screenshots. It replaced
waybar, swaync, mako and wofi for good. Hyprland is configured in Lua
(`~/dotfiles/hypr/hyprland.lua`, linked to `~/.config/hypr`); the same file runs
on both machines, with per-host settings keyed by hostname near its top.

## Steps

Run these from a terminal inside Hyprland.

1. `cd ~/dotfiles && git pull`
2. `quickshell/setup.sh --check` to see what is missing, then `quickshell/setup.sh`
   to do it. It installs packages (asks for sudo), installs or updates farv
   (asks for sudo), sets Files as the app for folders, stops the old bar and
   daemons, starts Quickshell, reloads Hyprland, and ends with a list of what it
   left for you. It is safe to run again.
3. `arch/applications/install.sh` copies the launcher entries (Drive, Fastmail,
   Messenger, Plex, YouTube ...) to `~/.local/share/applications`. They are
   copies, not links: run it again whenever an entry changes.
4. Check the result: `hyprctl configerrors` should print nothing, and the
   Quickshell log should be clean (command under "Checking" below).

## What is not in the repository

Copy or redo these by hand; none of them may ever be committed (the repo is
public).

- `~/.config/fastmail-calendar/credentials`: the calendar popup's Fastmail
  login. Copy the file from the laptop. Never print it, commit it, or let it
  appear in a screenshot.
- `~/.config/plex/token`: without it the launcher finds no shows or films.
- Wallpapers: `rsync -a defiant:.config/farv/themes/ ~/.config/farv/themes/ && farv reload`
- The Google Drive window is a Brave with its own profile
  (`~/.local/share/brave-drive`): sign in to Google there once.
- farv is installed root-owned from `~/source/farv`; only the user can update
  it (`sudo ./reinstall.sh` there).
- Leftovers the setup script names but does not remove: `sudo pacman -Rns` of
  the old bar and menu packages.

## What to expect to differ on the desktop

Nothing below has been seen on the desktop. Check these first if something
looks wrong.

- **Screens.** The laptop has one 1920x1200 (logical) screen. The bar is made
  per screen; the launcher, pickers and switcher open on the screen with focus.
  The launcher panel is 1040x580 hanging from the bar's top-right corner; it
  clamps to smaller screens but has not been seen on a large or second one.
- **NVIDIA.** Live window previews (launcher, Alt-Tab, peek, overview) use
  screencopy, and panels use blur and translucency. All untested on NVIDIA.
- **Style.** Only the `glass` style (floating bar, round, translucent) has been
  looked at with the newest launcher. The attached-strip and cut-corner styles
  are handled in code but unseen. `farv style list` / `farv style use <name>`.
- **Keyboard.** The Alt-Tab and Super-Tab fixes watch raw key events for the
  xkb keycodes of Alt (64, 108) and Super (133, 134). Confirmed for Alt through
  keyd on the laptop; another keyboard or remapper could report other codes.
- **Workspaces.** Apps have homes: 4 Fastmail, 5 chat (Signal, Messenger),
  6 Plex, 7 YouTube, 8 Spotify, 9 Claude, 11 Drive. Alt+number counts along the
  workspaces shown in the bar, not by workspace number (an experiment; a number
  past the end of the bar is still that workspace number).
- **Autostart.** Switching to an empty workspace 1, 2, 4, 5 or 9 starts its app.
  The commands (`ghostty`, `brave`, `fastmail`, `signal-desktop`,
  `claude-desktop`) must exist on the desktop.

## Known to be untested anywhere

- Installing or removing a package through the app store, and its key presses.
- Opening a file with Enter from the launcher's file search; Shift+Enter on one.
- The launcher's tooltip on the start button.
- The chat rule for Signal and Messenger, and the Fastmail rule for the Brave
  web-app window (the Fastmail app itself is the one in use).

## Checking and testing without getting in the way

- Quickshell reloads itself when a QML file is saved. Errors since the last
  reload:
  `quickshell log -p ~/dotfiles/quickshell 2>&1 | awk '/Configuration Loaded|Failed to load/{buf=""} {buf=buf"\n"$0} END{print buf}' | grep -E 'WARN|ERROR'`
- Panels open without a click:
  `quickshell ipc -p ~/dotfiles/quickshell call <target> <function>`
  (`launcher open`, `launcher find <text>`, `launcher close`, `store toggle`,
  `switcher act cancel <n>` ...). Use explicit open and close in tests, not
  `toggle`. An IPC function cannot be called `show`.
- Full-screen panels (launcher, store, pickers) take the keyboard. Do not open
  them on the user's screen while they work. Test on an invisible screen:
  `hyprctl eval 'hl.workspace_rule({ workspace = "97", monitor = "QSTEST", default = true })'`,
  `hyprctl eval 'hl.monitor({ output = "QSTEST", mode = "1920x1200@60", position = "12000x12000", scale = 1 })'`,
  `hyprctl output create headless QSTEST`, temporarily point the panel's
  `screen:` at it and set its keyboard focus to None, `grim -g` that region,
  then undo both and `hyprctl output remove QSTEST`.
- Do not inject key presses (wtype and the like) unless asked.
- Screenshots can hold personal things (terminals, chats, calendar): keep the
  region narrow and delete the file after looking.
- Hyprland is configured in Lua: `hyprctl dispatch "hl.dsp.…"`, `hyprctl eval`.
  The classic dispatch syntax is rejected. The API's stubs are in
  `/usr/share/hypr/stubs/hl.meta.lua`.

## House rules

- Commit and push only when the user asks.
- The repository is public: no credentials, tokens, wallpapers from wallhaven,
  or the user's email address in it or in requests to outside services.
- Comments and commit messages are plain, short sentences in the style of the
  existing ones.

## Where things are

- `quickshell/shell.qml`: the bar and what hangs from it. `bar.jsonc`: its
  modules, workspace icons and app icons.
- `quickshell/Launcher.qml`, `Start.qml`: the launcher and its button.
  `files.py` (file search, needs `fd`), `plex.py`, `store.py` + `Store.qml`.
- `quickshell/Switcher.qml` (Alt-Tab), `WorkspaceSwitcher.qml` (Super-Tab),
  `Peek.qml`, `Overview.qml`: window and workspace switching; their keys are
  bound in `hypr/hyprland.lua`.
- `quickshell/Style.qml`, `Theme.qml`: shape and colour, fed by farv.
- `quickshell/Desk.qml`: shared state and signals between panels.
- `quickshell/setup.sh`: the setup script; read its header.
