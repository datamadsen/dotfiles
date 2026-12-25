pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io

// How the windows of each workspace are arranged. Hyprland can give every
// workspace a tiling layout of its own; the choices are kept in a small file
// that hyprland.lua reads too, so they survive a reload of its configuration.
// "Floating" is no layout of Hyprland's: hyprland.lua floats every window of
// the workspace (float_workspace there).
Singleton {
    id: root

    // what there is to choose from, as Hyprland's layout and, for "master", where the main window sits
    readonly property var options: [
        { key: "tiles", name: "Tiles", detail: "Each new window halves the last", layout: "dwindle", orientation: "" },
        { key: "main", name: "Main + stack", detail: "One large window, the rest beside it", layout: "master", orientation: "left", flip: "right" },
        { key: "top", name: "Main on top", detail: "One large window, the rest below", layout: "master", orientation: "top", flip: "bottom" },
        { key: "centre", name: "Centred main", detail: "The main window between the others", layout: "master", orientation: "center" },
        { key: "columns", name: "Columns", detail: "Side by side, scrolling off the edge", layout: "scrolling", orientation: "" },
        { key: "single", name: "One at a time", detail: "Every window fills the screen", layout: "monocle", orientation: "" },
        { key: "float", name: "Floating", detail: "Windows anywhere, at any size", layout: "float", orientation: "" }
    ]
    property var chosen: ({})     // workspace id -> key
    property var flipped: ({})    // workspace id -> its main window is on the side across
    property var turns: ({})      // workspace id -> the tiles were last mirrored top to bottom
    signal panelRequested()       // open the panel without the pointer (launcher, key), or close it
    signal closeRequested()       // Escape
    signal keysRequested()        // "?": the panel folds its list of keys out or in
    property bool noWarps: false  // Hyprland's cursor.no_warps, to put back
    readonly property string file: (Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state") + "/hypr-layouts"

    function of(ws) {
        return chosen[ws] ?? "tiles";
    }

    // one window is the main one and the others are arranged around it
    function hasMain(key) {
        return option(key).layout === "master";
    }

    function option(key) {
        return options.find(o => o.key === key) ?? options[0];
    }

    function apply(ws, key) {
        const o = options.find(x => x.key === key);
        if (!o || !(ws > 0))
            return;
        const next = Object.assign({}, chosen), turned = Object.assign({}, flipped);
        next[ws] = key;
        delete turned[ws];
        chosen = next;
        flipped = turned;
        commit(ws);
    }

    // where the main window of a workspace sits: the option's side, or the one across
    function orientation(ws) {
        const o = option(of(ws));
        return flipped[ws] && o.flip ? o.flip : o.orientation;
    }

    // Tell Hyprland what is chosen for a workspace, and keep it in the file.
    function commit(ws) {
        const o = option(of(ws)), side = orientation(ws);
        let rule = "float_workspace(" + ws + ", true)";
        if (o.layout !== "float") {
            // the windows that floated are tiled again first
            rule = 'float_workspace(' + ws + ', false) hl.workspace_rule({ workspace = "' + ws + '", layout = "' + o.layout + '"';
            if (side)
                rule += ', layout_opts = { orientation = "' + side + '" }';
            rule += " })";
        }
        // one line per workspace: id, layout, orientation
        const lines = Object.keys(chosen).map(id => {
            const x = option(chosen[id]), at = orientation(id);
            return id + " " + x.layout + (at ? " " + at : "");
        }).join("\n");
        // a workspace that is "master" already takes a new orientation only as a message
        const turn = side && Hyprland.focusedWorkspace?.id === ws
            ? "; hyprctl dispatch 'hl.dsp.layout(\"orientation" + side + "\")'" : "";
        // the three-finger swipe suits itself to the layout (arrange_swipe in hyprland.lua)
        const swipe = "; hyprctl eval 'if arrange_swipe then arrange_swipe() end'";
        Quickshell.execDetached(["sh", "-c", "printf '%s\\n' \"$1\" > \"$2\"; hyprctl eval \"$3\"" + turn + swipe, "layouts", lines, file, rule]);
    }

    // The arrangement in use, mirrored. The ones with a main window move it to
    // the side across. "Tiles" takes turns: top and bottom change places, then
    // left and right, so four clicks pass all four mirror images. "One at a
    // time" has nothing to mirror, so it shows the next window.
    function flip(ws) {
        const key = of(ws);
        if (!(ws > 0) || Hyprland.focusedWorkspace?.id !== ws)
            return;
        if (key === "single")
            return tell("cyclenext");
        if (key === "tiles") {
            probe.running = true;
        } else if (option(key).flip) {
            const turned = Object.assign({}, flipped);
            turned[ws] = !turned[ws];
            flipped = turned;
            commit(ws);
        }
    }

    // Hyprland's tiles are a tree of splits, which it does not show. It is
    // read back from where the windows are: a group of windows is cut in two
    // where a straight line passes between them, nearest the middle first.
    function tree(rects) {
        if (rects.length < 2)
            return rects[0] ?? null;
        let best = null;
        for (const side of [0, 1]) {
            const lo = Math.min(...rects.map(r => r.at[side])), hi = Math.max(...rects.map(r => r.at[side] + r.size[side]));
            for (const edge of rects.map(r => r.at[side] + r.size[side])) {
                const a = rects.filter(r => r.at[side] + r.size[side] <= edge + 2), b = rects.filter(r => r.at[side] >= edge - 2);
                const off = Math.abs((edge - lo) / (hi - lo) - 0.5);
                if (a.length && b.length && a.length + b.length === rects.length && (!best || off < best.off))
                    best = { side: side, a: a, b: b, off: off };
            }
        }
        return best ? { side: best.side, a: tree(best.a), b: tree(best.b) } : null;
    }

    // the windows through which the splits along one side can be reached: a
    // split is swapped by way of a window that is one of its two halves
    function handles(node, side, out) {
        if (!node || node.side === undefined)
            return out;
        const leaf = [node.a, node.b].find(x => x && x.side === undefined);
        if (node.side === side && leaf)
            out.push(leaf.address);
        handles(node.a, side, out);
        handles(node.b, side, out);
        return out;
    }

    function flipTiles(clients) {
        const ws = Hyprland.focusedWorkspace?.id ?? 0;
        const here = clients.filter(c => c.workspace.id === ws && !c.floating && c.mapped && !c.hidden);
        const focused = here.find(c => c.focusHistoryID === 0);
        const root_ = tree(here);
        // top and bottom first, then left and right; whichever there is
        let side = turns[ws] ? 0 : 1;
        let via = handles(root_, side, []);
        if (!via.length) {
            side = 1 - side;
            via = handles(root_, side, []);
        }
        if (!via.length)
            return;
        const next = Object.assign({}, turns);
        next[ws] = side === 1;
        turns = next;
        // the pointer stays where it is while the focus goes round
        const focus = address => 'hl.dispatch(hl.dsp.focus({ window = "address:' + address + '" })) ';
        let lua = "hl.config({ cursor = { no_warps = true } }) ";
        for (const address of via)
            lua += focus(address) + 'hl.dispatch(hl.dsp.layout("swapsplit")) ';
        if (focused)
            lua += focus(focused.address);
        lua += "hl.config({ cursor = { no_warps = " + noWarps + " } })";
        Quickshell.execDetached(["hyprctl", "eval", lua]);
    }

    Process {
        id: probe
        command: ["sh", "-c", "hyprctl getoption cursor:no_warps; echo; hyprctl -j clients"]
        stdout: StdioCollector {
            onStreamFinished: {
                const cut = text.indexOf("[");
                if (cut < 0)
                    return;
                root.noWarps = /bool:\s*true/.test(text.slice(0, cut));
                root.flipTiles(JSON.parse(text.slice(cut)));
            }
        }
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

    // Give a window of the focused workspace the focus and, where there is a
    // main window, make it that one. The pointer is over the panel and stays
    // there: Hyprland is kept from moving it to the window.
    function pick(address, main) {
        const front = of(Hyprland.focusedWorkspace?.id ?? 0) === "float";   // a floating window comes to the front as well
        const lua = 'hl.config({ cursor = { no_warps = true } }) '
            + 'hl.dispatch(hl.dsp.focus({ window = "address:' + address + '" })) '
            + (main ? 'hl.dispatch(hl.dsp.layout("swapwithmaster master")) ' : "")
            + (front ? 'hl.dispatch(hl.dsp.window.alter_zorder({ mode = "top", window = "address:' + address + '" })) ' : "")
            + "hl.config({ cursor = { no_warps = WARPS } })";
        Quickshell.execDetached(["sh", "-c", 'w=false; hyprctl getoption cursor:no_warps | grep -q "bool: true" && w=true; '
            + 'hyprctl eval "$(printf %s "$1" | sed "s/WARPS/$w/")"', "pick", lua]);
    }

    // The floating windows of the focused workspace put in order: "cascade"
    // or "grid" (float_arrange in hyprland.lua).
    function arrange(how) {
        Quickshell.execDetached(["hyprctl", "eval", 'float_arrange("' + how + '")']);
    }

    // a message to the layout of the focused workspace (hl.dsp.layout)
    function tell(message) {
        Quickshell.execDetached(["hyprctl", "dispatch", 'hl.dsp.layout("' + message + '")']);
    }

    FileView {
        path: root.file
        printErrors: false
        onLoaded: {
            const map = {}, turned = {};
            for (const line of text().split("\n")) {
                const p = line.trim().split(/\s+/), side = p[2] ?? "";
                const o = root.options.find(x => x.layout === p[1] && (x.orientation === side || (side && x.flip === side)));
                if (o && Number(p[0]) > 0) {
                    map[Number(p[0])] = o.key;
                    if (side !== o.orientation)
                        turned[Number(p[0])] = true;
                }
            }
            root.chosen = map;
            root.flipped = turned;
        }
    }

    IpcHandler {
        target: "layout"

        function set(key: string): void {
            root.apply(Hyprland.focusedWorkspace?.id ?? 0, key);
        }

        function keys(): void {
            root.keysRequested();
        }

        function panel(): void {
            root.panelRequested();
        }

        function close(): void {
            root.closeRequested();
        }

        function flip(): void {
            root.flip(Hyprland.focusedWorkspace?.id ?? 0);
        }

        function cycle(): void {
            root.cycle(Hyprland.focusedWorkspace?.id ?? 0);
        }

        function current(): string {
            return root.of(Hyprland.focusedWorkspace?.id ?? 0);
        }
    }
}
