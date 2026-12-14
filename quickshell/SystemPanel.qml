import QtQuick
import Quickshell
import Quickshell.Bluetooth
import Quickshell.Io
import Quickshell.Services.Pipewire

// Everything about this machine in one panel under the computer item: which
// machine it is, volume and brightness, the toggles, where sound plays and
// which Bluetooth devices are connected, how full memory and the
// disks are and whether anything needs a look, and the power actions.
// The toggles, status rows and power actions come from the same script as the
// wofi menu (hypr/scripts/power-menu.sh --tsv); the machine facts from host.py.
BarPopup {
    id: root

    // filled in by the computer module when it loads, so the panel has its
    // facts even when a key bind opens it
    property Item home: null
    readonly property var sys: (target ?? home)?.info?.system ?? null

    property var entries: []
    property string armed: ""   // power action waiting for its confirming click
    readonly property var toggles: entries.filter(e => e.section === "toggle")
    // the script's "now playing" row is left out: the media card shows that
    readonly property var statuses: entries.filter(e => e.section === "status" && !e.command.startsWith("playerctl "))
    readonly property var powers: entries.filter(e => e.section === "power")
    readonly property var risky: ["Reboot", "Shutdown", "Logout"]
    readonly property var sink: Pipewire.defaultAudioSink
    // every place sound can go, and the Bluetooth devices connected now
    readonly property var outputs: Pipewire.nodes.values.filter(n => n.isSink && !n.isStream && n.audio)
    readonly property var paired: Bluetooth.devices.values.filter(d => d.connected)

    function deviceIcon(kind) {
        return String.fromCodePoint(/audio|head/.test(kind) ? 0xF02CB : /keyboard/.test(kind) ? 0xF030C : /mouse/.test(kind) ? 0xF037D : 0xF00AF);
    }

    readonly property var real: (sys?.addresses ?? []).filter(a => !a.virtual)
    readonly property int virtualCount: (sys?.addresses ?? []).length - real.length
    readonly property var meters: {
        if (!sys)
            return [];
        const list = [];
        if (sys.memory)
            list.push({ name: "memory", used: sys.memory.used, total: sys.memory.total, warn: false });
        for (const d of sys.disks)
            list.push({ name: d.mount, used: d.used, total: d.total, warn: d.warn });
        return list;
    }
    // only what needs a look
    readonly property var concerns: {
        if (!sys)
            return [];
        const rows = [];
        // one row a failed unit, with the error it logged underneath
        for (const f of sys.failures ?? sys.failed.map(unit => ({ unit: unit, why: "" })))
            rows.push({ name: "services", value: f.unit.replace(/^user /, "").replace(/\.service$/, "") + " failed", detail: f.unit.startsWith("user ") ? "user service" : "system service", note: f.why, warn: true });
        if (sys.reboot)
            rows.push({ name: "kernel", value: "reboot needed", detail: "running " + (sys.versions[1] ?? ""), warn: true });
        if (sys.updates.count)
            rows.push({ name: "updates", value: sys.updates.count + " pending", detail: sys.updates.names.join(", ") + (sys.updates.count > sys.updates.names.length ? "…" : ""), warn: false });
        return rows;
    }

    function gib(bytes) {
        return Math.round(bytes / 1073741824);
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

    // the computer module's own click action: upgrade, or inspect failed units
    function act() {
        const module = target ?? home;
        close();
        if (module)
            module.run("on-click");
    }

    panelWidth: 400
    onShownChanged: Desk.levelsOpen = shown
    onOpening: {
        armed = "";
        loader.running = true;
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

    component Rule: Rectangle {
        width: parent.width
        height: 1
        color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.12)
    }

    // ---- which machine ----
    Item {
        width: parent.width
        height: 48

        Text {
            id: glyph
            anchors.verticalCenter: parent.verticalCenter
            text: root.sys?.icon ?? ""
            color: Theme.text
            font.family: Theme.font
            font.pixelSize: 40
        }

        Column {
            anchors.left: glyph.right
            anchors.leftMargin: 14
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            spacing: 2

            Text {
                text: root.sys?.host ?? ""
                color: Theme.text
                font.family: Theme.font
                font.pixelSize: Theme.fontSize + 2
            }

            Text {
                width: parent.width
                text: [root.sys?.versions[0] ?? "", root.sys?.uptime ? "up " + root.sys.uptime : ""].filter(s => s !== "").join("  ·  ")
                elide: Text.ElideRight
                color: Theme.dim
                font.family: Theme.font
                font.pixelSize: Theme.fontSize - 4
            }
        }
    }

    Rule {}

    // ---- what is playing ----
    MediaCard {
        id: media
        width: parent.width
        visible: available
        active: root.shown
    }

    Rule {
        visible: media.available
    }

    // ---- levels and toggles ----
    Column {
        width: parent.width
        spacing: 12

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

        Grid {
            id: tiles

            width: parent.width
            columns: 3
            spacing: 8

            Repeater {
                model: root.toggles

                Box {
                    id: tile

                    required property var modelData
                    readonly property var words: modelData.text.split(" ")
                    readonly property string state: words[words.length - 1]
                    readonly property bool on: state === "on"

                    width: (tiles.width - 16) / 3
                    height: 62
                    radius: Style.radiusMid
                    color: on ? Qt.rgba(Theme.border.r, Theme.border.g, Theme.border.b, tileArea.containsMouse ? 0.75 : 0.6)
                              : Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, tileArea.containsMouse ? 0.14 : 0.07)
                    Behavior on color { ColorAnimation { duration: 140 } }

                    Text {
                        x: 10
                        y: 8
                        text: tile.modelData.icon
                        color: Theme.text
                        opacity: tile.on ? 1 : 0.6
                        font.family: Theme.font
                        font.pixelSize: Theme.fontSize + 4
                    }

                    Text {
                        x: 10
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: 7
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
                        y: 10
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
    }

    // ---- where sound plays, and what is connected ----
    Rule {
        visible: devices.visible
    }

    Column {
        id: devices

        width: parent.width
        visible: root.outputs.length > 0 || root.paired.length > 0

        Text {
            visible: root.outputs.length > 0
            text: "Sound plays on"
            bottomPadding: 2
            x: 4
            color: Theme.dim
            font.family: Theme.font
            font.pixelSize: Theme.fontSize - 4
        }

        Repeater {
            model: root.outputs

            DeviceRow {
                icon: String.fromCodePoint(modelData.name.startsWith("bluez") ? 0xF02CB : 0xF057E)
                name: modelData.description || modelData.nickname || modelData.name
                current: modelData === root.sink
                note: current ? "playing here" : ""
                clickable: !current
                onChosen: Pipewire.preferredDefaultAudioSink = modelData
            }
        }

        Text {
            visible: root.paired.length > 0
            text: "Bluetooth"
            topPadding: root.outputs.length > 0 ? 10 : 0
            bottomPadding: 2
            x: 4
            color: Theme.dim
            font.family: Theme.font
            font.pixelSize: Theme.fontSize - 4
        }

        Repeater {
            model: root.paired

            DeviceRow {
                icon: root.deviceIcon(modelData.icon)
                name: modelData.name
                note: modelData.batteryAvailable ? Math.round(modelData.battery * 100) + "%" : "connected"
            }
        }
    }

    Rule {}

    // ---- how the machine is doing ----
    Column {
        width: parent.width
        spacing: 12

        Item {
            width: parent.width
            height: healthHeading.implicitHeight

            Text {
                id: healthHeading
                text: root.concerns.length ? "Needs a look" : "All good" + (root.sys?.updates.last ? "  ·  last upgrade " + root.sys.updates.last : "")
                color: Theme.dim
                font.family: Theme.font
                font.pixelSize: Theme.fontSize - 4
            }

            Text {
                anchors.right: parent.right
                text: (root.sys?.action ?? "").replace(/^./, c => c.toUpperCase()).replace("Run a system upgrade", "Upgrade") + " ↗"
                color: actArea.containsMouse ? Theme.text : Theme.dim
                font: healthHeading.font
                Behavior on color { ColorAnimation { duration: 120 } }

                MouseArea {
                    id: actArea
                    anchors.fill: parent
                    anchors.margins: -6
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.act()
                }
            }
        }

        Repeater {
            model: root.concerns

            Item {
                id: concern

                required property var modelData

                width: parent.width
                height: concernValue.implicitHeight + (concernNote.visible ? concernNote.implicitHeight + 3 : 0)

                Box {
                    anchors.verticalCenter: concernValue.verticalCenter
                    width: 6
                    height: 6
                    radius: Style.pill(height)
                    color: concern.modelData.warn ? Theme.border : Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.25)
                }

                Text {
                    id: concernValue
                    x: 18
                    text: concern.modelData.value
                    color: concern.modelData.warn ? Theme.border : Theme.text
                    font.family: Theme.font
                    font.pixelSize: Theme.fontSize - 3
                }

                Text {
                    anchors.left: concernValue.right
                    anchors.leftMargin: 12
                    anchors.right: parent.right
                    anchors.baseline: concernValue.baseline
                    horizontalAlignment: Text.AlignRight
                    text: concern.modelData.detail
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    color: Theme.dim
                    opacity: 0.8
                    font.family: Theme.font
                    font.pixelSize: Theme.fontSize - 5
                }

                // why, in the unit's own words
                Text {
                    id: concernNote
                    visible: text !== ""
                    x: 18
                    width: parent.width - x
                    anchors.top: concernValue.bottom
                    anchors.topMargin: 3
                    text: concern.modelData.note ?? ""
                    textFormat: Text.PlainText
                    wrapMode: Text.Wrap
                    maximumLineCount: 3
                    elide: Text.ElideRight
                    color: Theme.dim
                    font.family: Theme.font
                    font.pixelSize: Theme.fontSize - 5
                }
            }
        }

        // memory and the disks side by side
        Row {
            id: meterRow

            width: parent.width
            spacing: 14

            Repeater {
                model: root.meters

                Column {
                    id: meter

                    required property var modelData
                    readonly property real part: modelData.total > 0 ? modelData.used / modelData.total : 0

                    width: (meterRow.width - meterRow.spacing * (root.meters.length - 1)) / Math.max(1, root.meters.length)
                    spacing: 5

                    Item {
                        width: parent.width
                        height: meterName.implicitHeight

                        Text {
                            id: meterName
                            text: meter.modelData.name
                            color: Theme.text
                            font.family: Theme.font
                            font.pixelSize: Theme.fontSize - 3
                        }

                        Text {
                            anchors.right: parent.right
                            text: Math.round(meter.part * 100) + "%"
                            color: meter.modelData.warn ? Theme.border : Theme.text
                            font.family: Theme.font
                            font.pixelSize: Theme.fontSize - 3
                        }
                    }

                    Box {
                        width: parent.width
                        height: Style.track
                        radius: Style.pill(height)
                        color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.12)

                        Box {
                            width: parent.width * Math.min(1, meter.part)
                            height: parent.height
                            radius: parent.radius
                            color: meter.modelData.warn ? Theme.border : Theme.text
                            Behavior on width { NumberAnimation { duration: 300; easing.type: Easing.OutCubic } }
                        }
                    }

                    Text {
                        text: root.gib(meter.modelData.used) + " / " + root.gib(meter.modelData.total) + " GiB"
                        color: Theme.dim
                        font.family: Theme.font
                        font.pixelSize: Theme.fontSize - 5
                    }
                }
            }
        }
    }

    Rule {}

    // ---- theme, battery, network ----
    Column {
        width: parent.width

        Repeater {
            model: root.statuses

            Box {
                id: line

                required property var modelData
                // the network row also carries this machine's address
                readonly property string detail: modelData.text.startsWith("Wi-Fi") || modelData.text.startsWith("Ethernet") ? (root.real[0]?.address ?? "") : ""

                width: parent.width
                height: 30
                radius: Style.radiusSmall
                color: lineArea.containsMouse ? Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.08) : "transparent"

                Text {
                    x: 4
                    width: 22
                    anchors.verticalCenter: parent.verticalCenter
                    horizontalAlignment: Text.AlignHCenter
                    text: line.modelData.icon
                    color: Theme.text
                    font.family: Theme.font
                    font.pixelSize: Theme.fontSize
                }

                Text {
                    id: lineText
                    x: 38
                    width: Math.min(implicitWidth, parent.width - 46 - lineDetail.implicitWidth - 12)
                    anchors.verticalCenter: parent.verticalCenter
                    text: line.modelData.text
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    color: Theme.text
                    font.family: Theme.font
                    font.pixelSize: Theme.fontSize - 2
                }

                Text {
                    id: lineDetail
                    anchors.right: parent.right
                    anchors.rightMargin: 6
                    anchors.verticalCenter: parent.verticalCenter
                    text: line.detail
                    color: Theme.dim
                    font.family: Theme.font
                    font.pixelSize: Theme.fontSize - 4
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
                        // and the battery row the battery panel instead of a terminal
                        else if (line.modelData.command.includes("battery.py info"))
                            Desk.batteryRequested();
                        else
                            root.run(line.modelData.command);
                    }
                }
            }
        }

        // the other addresses, quietly
        Text {
            visible: text !== ""
            x: 38
            topPadding: 4
            text: root.real.slice(1).map(a => a.name + " " + a.address).concat(root.virtualCount > 0 ? ["+ " + root.virtualCount + " virtual"] : []).join("  ·  ")
            color: Theme.dim
            opacity: 0.8
            font.family: Theme.font
            font.pixelSize: Theme.fontSize - 5
        }
    }

    Rule {}

    // ---- power ----
    Row {
        id: powerRow

        width: parent.width
        spacing: 6

        Repeater {
            model: root.powers

            Box {
                id: button

                required property var modelData
                readonly property bool waiting: root.armed === modelData.text

                width: (powerRow.width - 6 * (root.powers.length - 1)) / Math.max(1, root.powers.length)
                height: 58
                radius: Style.radiusMid
                color: waiting ? Theme.border : Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, buttonArea.containsMouse ? 0.14 : 0.07)
                Behavior on color { ColorAnimation { duration: 140 } }

                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: 9
                    text: button.modelData.icon
                    color: Theme.text
                    font.family: Theme.font
                    font.pixelSize: Theme.fontSize + 4
                }

                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: 6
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
