pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Hyprland

// Shared knowledge about workspaces and windows, used by the peek, the
// Alt-Tab switcher and the overview.
Singleton {
    id: root

    signal themePickerRequested()
    signal wallpaperPickerRequested()
    signal batteryRequested()
    signal clipboardRequested()
    signal emojiRequested()
    signal screenshotRequested()
    signal swapRequested()
    signal swapOpened()
    // the system panel with its volume and brightness sliders is showing
    property bool levelsOpen: false

    readonly property var conf: BarConfig.cfg["hyprland/workspaces"] ?? {}

    // the screen the pointer/keyboard is on
    readonly property var screen: Quickshell.screens.find(s => s.name === Hyprland.focusedMonitor?.name) ?? Quickshell.screens[0]

    // persistent workspaces from bar.jsonc plus any others that exist
    readonly property var workspaceIds: {
        const set = new Set(Object.keys(conf["persistent-workspaces"] ?? {}).map(Number));
        for (const ws of Hyprland.workspaces.values) {
            if (ws.id > 0)
                set.add(ws.id);
        }
        return [...set].sort((a, b) => a - b);
    }

    // windows in most-recently-used order: tracked from focus changes, with
    // Hyprland's own focus history for windows not focused since startup
    property var mru: []
    readonly property var windows: {
        const all = Hyprland.toplevels.values;
        const known = mru.filter(t => all.includes(t));
        const rest = all.filter(t => !known.includes(t));
        rest.sort((a, b) => (a.lastIpcObject.focusHistoryID ?? 999) - (b.lastIpcObject.focusHistoryID ?? 999));
        return known.concat(rest);
    }

    // "app-icons" from bar.jsonc, with the patterns ready to test
    readonly property var appIcons: (conf["app-icons"] ?? []).map(a => ({
        match: new RegExp(a.class, "i"), icon: a.icon, scale: a.scale ?? 1
    }))

    // What stands for a workspace: the app used last on it, if it is one we
    // have an icon for, else the icon given to the number in bar.jsonc.
    function workspaceApp(id) {
        for (const win of windows) {
            if (win.workspace?.id !== id)
                continue;
            const cls = win.wayland?.appId ?? win.lastIpcObject.class ?? "";
            const app = appIcons.find(a => a.match.test(cls));
            if (app)
                return app;
        }
        return null;
    }

    function workspaceIcon(id) {
        return workspaceApp(id)?.icon ?? conf["format-icons"]?.[id] ?? conf["format-icons"]?.default ?? "";
    }

    function workspaceIconScale(id) {
        return workspaceApp(id)?.scale ?? 1;
    }

    function workspaceName(id) {
        return (conf.tooltips?.[id] ?? conf.tooltips?.default ?? "Workspace {name}").replace("{name}", id);
    }

    // Through hyprctl: Quickshell's own Hyprland.dispatch does not get these
    // Lua dispatchers through.
    function dispatch(lua) {
        Quickshell.execDetached(["hyprctl", "dispatch", lua]);
    }

    function goWorkspace(id) {
        dispatch("hl.dsp.focus({ workspace = " + id + " })");
    }

    function focusWindow(win) {
        dispatch('hl.dsp.focus({ window = "address:0x' + win.address.replace(/^0x/, "") + '" })');
    }

    Component.onCompleted: Hyprland.refreshToplevels()

    Connections {
        target: Hyprland

        function onActiveToplevelChanged() {
            const t = Hyprland.activeToplevel;
            if (t)
                root.mru = [t].concat(root.mru.filter(x => x !== t));
        }
    }
}
