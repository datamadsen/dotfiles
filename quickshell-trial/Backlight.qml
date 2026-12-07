pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Screen brightness, 0..1 on the same curve the brightness keys use
// (brightnessctl -e4), read from sysfs and set through brightnessctl.
Singleton {
    id: root

    property string file: ""
    property real max: 1
    property real level: 0
    readonly property bool available: file !== ""

    function set(value) {
        const percent = Math.round(Math.max(0.01, Math.min(1, value)) * 100);
        Quickshell.execDetached(["brightnessctl", "-q", "-e4", "set", percent + "%"]);
    }

    Process {
        running: true
        command: ["sh", "-c", "for d in /sys/class/backlight/*; do echo \"$d\"; cat \"$d/max_brightness\"; break; done"]
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = text.trim().split("\n");
                if (lines.length === 2 && Number(lines[1]) > 0) {
                    root.max = Number(lines[1]);
                    root.file = lines[0] + "/brightness";
                }
            }
        }
    }

    FileView {
        path: root.file
        watchChanges: true
        onFileChanged: reload()
        onLoaded: root.level = Math.pow(Number(text()) / root.max, 1 / 4)
    }
}
