pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io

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
    signal storeRequested()
    signal launcherRequested()      // the bar's start button was clicked
    property bool launcherOpen: false
    // Alt is held: the bar numbers its workspaces, as Alt + a number counts them
    property bool numbersShown: false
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
    // Only the ones on a workspace: Hyprland also tells of X11 windows that
    // are never shown (Steam and Wine keep dozens), which are no one's to pick.
    readonly property var windows: {
        const all = Hyprland.toplevels.values.filter(t => t.workspace);
        const known = mru.filter(t => all.includes(t));
        const rest = all.filter(t => !known.includes(t));
        rest.sort((a, b) => (a.lastIpcObject.focusHistoryID ?? 999) - (b.lastIpcObject.focusHistoryID ?? 999));
        return known.concat(rest);
    }

    // "app-icons" from bar.jsonc, with the patterns ready to test
    readonly property var appIcons: (conf["app-icons"] ?? []).map(a => ({
        match: new RegExp(a.class, "i"), icon: a.icon, scale: a.scale ?? 1
    }))

    // What stands for a workspace: the app that came to it first, if it is
    // one we have an icon for, else the icon given to the number in bar.jsonc.
    // Once set it stays, whatever is opened or focused there later, until the
    // workspace is empty again.
    property var firstApps: ({})   // workspace id -> the class of that app
    // The same as it was when the bar last ran: who came first cannot be
    // asked of Hyprland, so over a reload of the bar it is kept in a file.
    property var rememberedApps: ({})
    property bool storeRead: false   // nothing is written before the file was looked at
    // every window with where it is and what it is: a change here is a
    // window that came, went, moved or told its class
    readonly property string census: (Hyprland.toplevels.values ?? [])
        .map(t => (t?.workspace?.id ?? 0) + ":" + (t?.wayland?.appId ?? t?.lastIpcObject?.class ?? "")).join("\n")
    onCensusChanged: settleApps()
    onAppIconsChanged: settleApps()

    function settleApps() {
        const next = {};
        const here = census.split("\n").map(line => {
            const cut = line.indexOf(":");
            return { id: Number(line.slice(0, cut)), cls: line.slice(cut + 1) };
        }).filter(w => w.id > 0);
        for (const w of here) {
            if (next[w.id] !== undefined)
                continue;
            const was = firstApps[w.id] ?? rememberedApps[w.id];
            if (firstApps[w.id] !== undefined)
                next[w.id] = was;
            else if (was !== undefined && here.some(o => o.id === w.id && o.cls === was))
                next[w.id] = was;   // still there since the bar last ran
            else if (appIcons.some(a => a.match.test(w.cls)))
                next[w.id] = w.cls;
        }
        if (JSON.stringify(next) === JSON.stringify(firstApps))
            return;
        firstApps = next;
        if (storeRead)
            appStore.setText(JSON.stringify(next));
    }

    FileView {
        id: appStore

        path: Quickshell.statePath("workspace-apps.json")
        printErrors: false
        onLoaded: {
            try {
                root.rememberedApps = JSON.parse(text());
            } catch (e) {}
            if (root.storeRead)
                return;   // our own writing
            root.storeRead = true;
            root.firstApps = {};
            root.settleApps();
        }
        onLoadFailed: {
            root.storeRead = true;
            appStore.setText(JSON.stringify(root.firstApps));
        }
    }

    function workspaceApp(id) {
        const cls = firstApps[id];
        return cls === undefined ? null : appIcons.find(a => a.match.test(cls)) ?? null;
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

    // Open a web page and go to it. A browser on another workspace does not
    // come forward by itself: its window only asks for attention, so for a
    // few seconds after opening a page the window that asks is given focus.
    function openLink(url) {
        if (!/^https?:\/\//.test(url))
            return;
        Quickshell.execDetached(["xdg-open", url]);
        following.restart();
    }

    readonly property var asking: Hyprland.toplevels.values.find(t => t.urgent) ?? null
    onAskingChanged: {
        if (asking && following.running) {
            following.stop();
            focusWindow(asking);
        }
    }

    Timer {
        id: following
        interval: 4000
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
