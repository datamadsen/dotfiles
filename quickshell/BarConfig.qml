pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// The bar's modules, their scripts, icons and click actions: bar.jsonc beside
// this file (it began as the waybar config, and keeps that layout).
Singleton {
    id: root

    property var cfg: ({})
    readonly property var rightModules: (cfg["modules-right"] ?? []).filter(n => n.startsWith("custom/"))

    FileView {
        path: Quickshell.shellDir + "/bar.jsonc"
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            try {
                // JSON plus // comments
                root.cfg = JSON.parse(text().replace(/^\s*\/\/.*$/gm, "").replace(/,\s*\/\/.*$/gm, ","));
            } catch (e) {
                console.error("could not parse bar.jsonc:", e);
            }
        }
    }
}
