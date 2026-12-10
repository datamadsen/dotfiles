pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// The shape of things, as farv's current style says (farv style use <name>):
// how round corners are, whether panels are solid or let what is behind show
// through, whether the bar is a strip or floats. Colours stay with Theme.
// Without a style everything is square and solid: the look this bar began with.
Singleton {
    id: root

    // ---- the style's tokens (~/.config/farv/current-style/style.conf) ----
    property real rounding: 0           // corner radius of windows
    property real gapsOut: 0            // space between windows and the screen edge
    property real opacity: 1            // how solid panels are
    property bool floatingBar: false
    property bool cut: false            // corners sliced off straight instead of rounded (see Box)
    property bool accentOutline: true   // panels outlined in the accent colour, else a faint line

    readonly property string path: Theme.stylePath
    readonly property string name: path === "" ? "" : (path.split("/").slice(-2, -1)[0] ?? "")
    property var available: []          // the styles farv knows

    // ---- what the panels make of them ----
    readonly property bool soft: rounding > 0
    // corner radii, from the largest surfaces to the smallest
    readonly property real radiusLarge: soft ? rounding + 6 : 0                 // launcher-size panels
    readonly property real radius: soft ? rounding + 4 : 0                      // popups, toasts
    readonly property real radiusMid: soft ? Math.max(4, rounding - 2) : 0      // cards, tiles, pictures
    readonly property real radiusSmall: soft ? Math.max(3, rounding - 6) : 0    // rows, buttons, highlights
    readonly property color surface: Qt.rgba(Theme.raised.r, Theme.raised.g, Theme.raised.b, opacity)
    readonly property color outline: accentOutline ? Theme.border : Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, Theme.dark ? 0.14 : 0.2)
    readonly property int track: soft ? 6 : 4                                   // thickness of meters
    readonly property int lift: soft ? 8 : 4                                    // gap between the bar and what hangs under it
    readonly property int inset: floatingBar ? Math.max(6, gapsOut) : 0         // room around a floating bar
    readonly property int edge: Math.max(8, inset)                              // what popups keep from the screen's side
    readonly property int barStrip: floatingBar ? 34 : 36                       // the height of the bar itself
    // the start button, last on the bar: the launcher hangs from it (Start.qml, Launcher.qml)
    readonly property int startWidth: floatingBar ? 40 : 36
    readonly property int startGap: floatingBar ? inset : 8                     // between it and the screen's side

    // fully round ends for something this tall, when the style is round at all
    function pill(size) {
        return soft ? size / 2 : 0;
    }

    function use(style) {
        if (switcher.running)
            return;
        switcher.command = ["farv", "style", "use", style];
        switcher.running = true;
    }

    function next() {
        if (available.length)
            use(available[(available.indexOf(name) + 1) % available.length]);
    }

    // ask farv again which styles there are
    function refresh() {
        lister.running = true;
    }

    function parse(text) {
        const tokens = {};
        for (const line of text.split("\n")) {
            const m = line.replace(/#.*$/, "").match(/^\s*(\w+)\s*=\s*(.*?)\s*$/);
            if (m)
                tokens[m[1]] = m[2];
        }
        return tokens;
    }

    function apply(tokens) {
        rounding = Number(tokens.rounding) || 0;
        gapsOut = Number(tokens.gaps_out) || 0;
        const solid = Number(tokens.opacity);
        opacity = solid > 0 && solid <= 1 ? solid : 1;
        floatingBar = tokens.bar === "floating";
        cut = tokens.corner === "cut";
        accentOutline = tokens.outline !== "subtle";
    }

    onPathChanged: {
        if (path === "")
            apply({});
    }

    FileView {
        id: tokens
        property bool failed: false
        path: root.path
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            failed = false;
            root.apply(root.parse(text()));
        }
        onLoadFailed: {
            failed = true;
            root.apply({});
        }
    }

    // A style's file can be gone for a moment (farv being reinstalled takes its
    // styles away and puts them back), and with it the watch on it: keep
    // asking until it can be read again.
    Timer {
        interval: 2000
        repeat: true
        running: tokens.failed && root.path !== ""
        onTriggered: tokens.reload()
    }

    Process {
        id: switcher
        // no waiting for Theme's next look at the links
        onExited: look.running = true
    }

    Process {
        id: look
        command: ["sh", "-c", "readlink -f \"$HOME/.config/farv/current-style/style.conf\" 2>/dev/null"]
        stdout: StdioCollector {
            onStreamFinished: Theme.stylePath = text.trim()
        }
    }

    Process {
        id: lister
        running: true
        // an older farv has no styles: then there is nothing to offer
        command: ["sh", "-c", "out=$(farv style list --plain 2>/dev/null) && printf '%s' \"$out\""]
        stdout: StdioCollector {
            onStreamFinished: root.available = text.split("\n").filter(line => /^[\w-]+$/.test(line))
        }
    }
}
