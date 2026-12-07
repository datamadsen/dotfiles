import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Services.Pipewire

// The power menu as a panel under the bar's power icon. Its entries come from
// the same script as the wofi menu (hypr/scripts/power-menu.sh --tsv), so the
// two never drift apart: toggles become tiles, status lines become rows, and
// the power actions sit along the bottom. Reboot, shutdown and logout need a
// second click.
PopupWindow {
    id: root

    required property var bar

    property bool shown: false
    property var entries: []
    property string armed: ""   // power action waiting for its confirming click

    readonly property int pad: 16
    readonly property var toggles: entries.filter(e => e.section === "toggle")
    readonly property var statuses: entries.filter(e => e.section === "status")
    readonly property var powers: entries.filter(e => e.section === "power")
    readonly property var risky: ["Reboot", "Shutdown", "Logout"]
    readonly property var sink: Pipewire.defaultAudioSink

    function toggle() {
        shown ? close() : open();
    }

    function open() {
        armed = "";
        loader.running = true;
        shown = true;
    }

    function close() {
        shown = false;
        armed = "";
    }

    function run(command) {
        Quickshell.execDetached(["sh", "-c", command]);
    }

    function parse(text) {
        const list = [];
        for (const line of text.split("\n")) {
            const parts = line.split("\t");
            if (parts.length < 3)
                continue;
            const space = parts[1].indexOf(" ");
            list.push({ section: parts[0], icon: parts[1].slice(0, space), text: parts[1].slice(space + 1), command: parts[2] });
        }
        return list;
    }

    anchor.window: bar
    // Room around the panel for its shadow (see CalendarPopup for why not above).
    readonly property int room: shadow.reach
    anchor.rect.x: bar.width - box.width - 8 - room
    anchor.rect.y: bar.height
    anchor.adjustment: PopupAdjustment.None   // the shadow's margin may run off the screen edge
    implicitWidth: box.width + 2 * room
    implicitHeight: box.height + 4 + room
    mask: Region { item: box }
    color: "transparent"
    visible: shown || box.opacity > 0

    // a click anywhere else closes the panel
    HyprlandFocusGrab {
        windows: [root, root.bar]
        active: root.shown
        onCleared: root.close()
    }

    PwObjectTracker {
        objects: root.sink ? [root.sink] : []
    }

    Process {
        id: loader
        command: ["sh", "-c", "~/.config/hypr/scripts/power-menu.sh --tsv"]
        running: true
        stdout: StdioCollector {
            onStreamFinished: root.entries = root.parse(text)
        }
    }

    // a toggle takes a moment to show up in the script's answer
    Timer {
        id: reload
        interval: 350
        onTriggered: loader.running = true
    }

    Timer {
        id: disarm
        interval: 3000
        onTriggered: root.armed = ""
    }

    Rectangle {
        id: box

        x: root.room
        y: 4
        width: 392
        height: content.height + 2 * root.pad
        color: Theme.raised
        border.color: Theme.border
        border.width: 1
        opacity: root.shown ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
        Behavior on height { enabled: root.shown; NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
        transform: Translate {
            y: root.shown ? 0 : -10
            Behavior on y { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
        }

        focus: true
        Keys.onEscapePressed: root.close()

        Shadow {
            id: shadow
            depth: 2
        }

        Column {
            id: content

            x: root.pad
            y: root.pad
            width: parent.width - 2 * root.pad
            spacing: 14

            // ---- levels ----
            Column {
                width: parent.width
                spacing: 4

                Slider {
                    width: parent.width
                    visible: root.sink !== null
                    icon: String.fromCodePoint(root.sink?.audio?.muted ? 0xF0581 : 0xF057E)
                    value: root.sink?.audio?.volume ?? 0
                    dimmed: root.sink?.audio?.muted ?? false
                    onMoved: value => {
                        if (root.sink?.audio)
                            root.sink.audio.volume = value;
                    }
                    onIconClicked: {
                        if (root.sink?.audio)
                            root.sink.audio.muted = !root.sink.audio.muted;
                    }
                }

                Slider {
                    width: parent.width
                    visible: Backlight.available
                    icon: String.fromCodePoint(0xF00DF)
                    value: Backlight.level
                    onMoved: value => Backlight.set(value)
                }
            }

            // ---- toggles ----
            Grid {
                width: parent.width
                columns: 3
                spacing: 8

                Repeater {
                    model: root.toggles

                    Rectangle {
                        id: tile

                        required property var modelData
                        readonly property var words: modelData.text.split(" ")
                        readonly property string state: words[words.length - 1]
                        readonly property bool on: state === "on"

                        width: (content.width - 16) / 3
                        height: 66
                        color: on ? Qt.rgba(Theme.border.r, Theme.border.g, Theme.border.b, tileArea.containsMouse ? 0.75 : 0.6)
                                  : Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, tileArea.containsMouse ? 0.14 : 0.07)
                        Behavior on color { ColorAnimation { duration: 140 } }

                        Text {
                            x: 10
                            y: 9
                            text: tile.modelData.icon
                            color: Theme.text
                            opacity: tile.on ? 1 : 0.6
                            font.family: Theme.font
                            font.pixelSize: Theme.fontSize + 4
                        }

                        Text {
                            x: 10
                            anchors.bottom: parent.bottom
                            anchors.bottomMargin: 8
                            width: parent.width - 16
                            text: tile.words.slice(0, -1).join(" ")
                            textFormat: Text.PlainText
                            elide: Text.ElideRight
                            color: Theme.text
                            opacity: tile.on ? 1 : 0.6
                            font.family: Theme.font
                            font.pixelSize: Theme.fontSize - 4
                        }

                        Text {
                            anchors.right: parent.right
                            anchors.rightMargin: 9
                            y: 11
                            text: tile.state
                            color: Theme.text
                            opacity: tile.on ? 0.9 : 0.45
                            font.family: Theme.font
                            font.pixelSize: Theme.fontSize - 5
                        }

                        MouseArea {
                            id: tileArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                root.run(tile.modelData.command);
                                reload.restart();
                            }
                        }
                    }
                }
            }

            // ---- status ----
            Column {
                width: parent.width

                Repeater {
                    model: root.statuses

                    Rectangle {
                        id: line

                        required property var modelData

                        width: content.width
                        height: 32
                        color: lineArea.containsMouse ? Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.08) : "transparent"

                        Text {
                            x: 8
                            width: 22
                            anchors.verticalCenter: parent.verticalCenter
                            horizontalAlignment: Text.AlignHCenter
                            text: line.modelData.icon
                            color: Theme.text
                            font.family: Theme.font
                            font.pixelSize: Theme.fontSize
                        }

                        Text {
                            x: 42
                            width: parent.width - 50
                            anchors.verticalCenter: parent.verticalCenter
                            text: line.modelData.text
                            textFormat: Text.PlainText
                            elide: Text.ElideRight
                            color: Theme.text
                            font.family: Theme.font
                            font.pixelSize: Theme.fontSize - 2
                        }

                        MouseArea {
                            id: lineArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                root.close();
                                // the theme row opens the gallery instead of the wofi list
                                if (line.modelData.command.includes("theme.py --pick"))
                                    Desk.themePickerRequested();
                                else
                                    root.run(line.modelData.command);
                            }
                        }
                    }
                }
            }

            Rectangle {
                width: parent.width
                height: 1
                color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.12)
            }

            // ---- power ----
            Row {
                width: parent.width
                spacing: 6

                Repeater {
                    model: root.powers

                    Rectangle {
                        id: button

                        required property var modelData
                        readonly property bool waiting: root.armed === modelData.text

                        width: (content.width - 6 * (root.powers.length - 1)) / Math.max(1, root.powers.length)
                        height: 62
                        color: waiting ? Theme.border : Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, buttonArea.containsMouse ? 0.14 : 0.07)
                        Behavior on color { ColorAnimation { duration: 140 } }

                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            y: 10
                            text: button.modelData.icon
                            color: Theme.text
                            font.family: Theme.font
                            font.pixelSize: Theme.fontSize + 4
                        }

                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            anchors.bottom: parent.bottom
                            anchors.bottomMargin: 7
                            text: button.waiting ? "sure?" : button.modelData.text
                            color: Theme.text
                            opacity: button.waiting ? 1 : 0.7
                            font.family: Theme.font
                            font.pixelSize: Theme.fontSize - 6
                        }

                        MouseArea {
                            id: buttonArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (root.risky.includes(button.modelData.text) && !button.waiting) {
                                    root.armed = button.modelData.text;
                                    disarm.restart();
                                } else {
                                    root.close();
                                    root.run(button.modelData.command);
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
