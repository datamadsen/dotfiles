pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Reads the existing waybar config so the trial bar uses the same modules,
// scripts, icons and click actions without duplicating any of them.
Singleton {
    id: root

    property var cfg: ({})
    readonly property var rightModules: (cfg["modules-right"] ?? []).filter(n => n.startsWith("custom/"))

    FileView {
        path: Quickshell.env("HOME") + "/.config/waybar/config"
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            try {
                // waybar's config is JSON plus // comments
                root.cfg = JSON.parse(text().replace(/^\s*\/\/.*$/gm, "").replace(/,\s*\/\/.*$/gm, ","));
            } catch (e) {
                console.error("could not parse the waybar config:", e);
            }
        }
    }
}
