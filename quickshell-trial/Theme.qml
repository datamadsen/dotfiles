pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Colours and wallpaper of the current farv theme. farv switches themes by
// repointing the links under ~/.config/farv/current, so a small loop watches
// where they point and everything here follows within a couple of seconds.
Singleton {
    id: root

    property color base: "#2e3440"
    property color text: "#d8dee9"
    property color border: "#5e81ac"
    // Stand-in for Pango's alpha='50%' spans in the tooltips.
    readonly property color dim: Qt.rgba((base.r + text.r) / 2, (base.g + text.g) / 2, (base.b + text.b) / 2, 1)

    // the real file behind the wallpaper link, so images reload when it changes
    property string wallpaper: ""
    property string palette: ""

    readonly property string font: "CaskaydiaMono Nerd Font Propo"
    readonly property int fontSize: 16

    function parse(css) {
        const re = /@define-color\s+(\w+)\s+(#[0-9a-fA-F]{3,8})\s*;/g;
        let m;
        while ((m = re.exec(css)) !== null) {
            if (m[1] === "base" || m[1] === "text" || m[1] === "border")
                root[m[1]] = m[2];
        }
    }

    FileView {
        path: root.palette
        onLoaded: root.parse(text())
    }

    Process {
        running: true
        command: ["setsid", "sh", "-c", "trap 'trap - TERM; kill 0' TERM; "
            + "d=$HOME/.config/farv/current; while :; do printf '%s\\t%s\\n' \"$(readlink -f $d/waybar.css)\" \"$(readlink -f $d/backgrounds/current-background)\"; sleep 2; done & wait"]
        stdout: SplitParser {
            onRead: line => {
                const parts = line.split("\t");
                if (parts.length !== 2)
                    return;
                if (parts[0] !== root.palette)
                    root.palette = parts[0];
                if (parts[1] !== root.wallpaper)
                    root.wallpaper = parts[1];
            }
        }
    }
}
