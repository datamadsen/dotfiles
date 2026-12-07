pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io

// How the windows of each workspace are arranged. Hyprland can give every
// workspace a tiling layout of its own; the choices are kept in a small file
// that hyprland.lua reads too, so they survive a reload of its configuration.
Singleton {
    id: root

    // what there is to choose from, as Hyprland's layout and, for "master", where the main window sits
    readonly property var options: [
        { key: "tiles", name: "Tiles", detail: "Each new window halves the last", layout: "dwindle", orientation: "" },
        { key: "main", name: "Main + stack", detail: "One large window, the rest beside it", layout: "master", orientation: "left" },
        { key: "top", name: "Main on top", detail: "One large window, the rest below", layout: "master", orientation: "top" },
        { key: "centre", name: "Centred main", detail: "The main window between the others", layout: "master", orientation: "center" },
        { key: "columns", name: "Columns", detail: "Side by side, scrolling off the edge", layout: "scrolling", orientation: "" },
        { key: "single", name: "One at a time", detail: "Every window fills the screen", layout: "monocle", orientation: "" }
    ]
    property var chosen: ({})     // workspace id -> key
    readonly property string file: (Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state") + "/hypr-layouts"

    function of(ws) {
        return chosen[ws] ?? "tiles";
    }

    function option(key) {
        return options.find(o => o.key === key) ?? options[0];
    }

    function apply(ws, key) {
        const o = options.find(x => x.key === key);
        if (!o || !(ws > 0))
            return;
        const next = Object.assign({}, chosen);
        next[ws] = key;
        chosen = next;
        let rule = 'hl.workspace_rule({ workspace = "' + ws + '", layout = "' + o.layout + '"';
        if (o.orientation)
            rule += ', layout_opts = { orientation = "' + o.orientation + '" }';
        rule += " })";
        // one line per workspace: id, layout, orientation
        const lines = Object.keys(next).map(id => {
            const x = option(next[id]);
            return id + " " + x.layout + (x.orientation ? " " + x.orientation : "");
        }).join("\n");
        // a workspace that is "master" already takes a new orientation only as a message
        const turn = o.orientation && Hyprland.focusedWorkspace?.id === ws
            ? "; hyprctl dispatch 'hl.dsp.layout(\"orientation" + o.orientation + "\")'" : "";
        Quickshell.execDetached(["sh", "-c", "printf '%s\\n' \"$1\" > \"$2\"; hyprctl eval \"$3\"" + turn, "layouts", lines, file, rule]);
    }

    // Move the windows of the focused workspace round: the focused window
    // changes places with each of the other n - 1 in turn, which shifts every
    // window one place. "One at a time" has no places, so it shows the next.
    function cycle(ws) {
        const focused = Hyprland.focusedWorkspace;
        const n = (focused?.toplevels.values ?? []).filter(t => !t.lastIpcObject.floating).length;
        if (!(n > 1) || focused.id !== ws)
            return;
        if (of(ws) === "single")
            return tell("cyclenext");
        Quickshell.execDetached(["hyprctl", "eval", "for _ = 1, " + (n - 1) + " do hl.dispatch(hl.dsp.window.swap({ next = true })) end"]);
    }

    // a message to the layout of the focused workspace (hl.dsp.layout)
    function tell(message) {
        Quickshell.execDetached(["hyprctl", "dispatch", 'hl.dsp.layout("' + message + '")']);
    }

    FileView {
        path: root.file
        printErrors: false
        onLoaded: {
            const map = {};
            for (const line of text().split("\n")) {
                const p = line.trim().split(/\s+/);
                const o = root.options.find(x => x.layout === p[1] && x.orientation === (p[2] ?? ""));
                if (o && Number(p[0]) > 0)
                    map[Number(p[0])] = o.key;
            }
            root.chosen = map;
        }
    }

    IpcHandler {
        target: "layout"

        function set(key: string): void {
            root.apply(Hyprland.focusedWorkspace?.id ?? 0, key);
        }

        function cycle(): void {
            root.cycle(Hyprland.focusedWorkspace?.id ?? 0);
        }

        function current(): string {
            return root.of(Hyprland.focusedWorkspace?.id ?? 0);
        }
    }
}
