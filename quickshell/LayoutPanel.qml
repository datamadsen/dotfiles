import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io

// Under the window title: how the windows of this workspace are arranged.
// The arrangement in use shows the windows where they are, and each of them
// can be clicked; the others are sketches of what they would do.
BarPopup {
    id: root

    readonly property var monitor: Hyprland.monitorFor(bar.screen)
    readonly property var ws: monitor?.activeWorkspace ?? null
    readonly property int wsId: ws?.id ?? 0
    readonly property string current: Layouts.of(wsId)
    readonly property bool floats: current === "float"   // floating windows are the ones arranged
    readonly property int count: (ws?.toplevels.values ?? []).filter(t => floats || !t.lastIpcObject.floating).length
    // What can be done in the arrangement in use: label, what it is, its key.
    // "flip" and "rotate" are ours (Layouts.flip, Layouts.cycle), the rest are
    // messages to Hyprland's layout. The keys work while the panel is open:
    // they are the "arrange" submap of hypr/hyprland.lua.
    readonly property var extras: ({
        tiles: [["Flip", "flip", "F"], ["Rotate", "rotate", "R"], ["Swap\u2026", "swap", "S"]],
        main: [["Flip", "flip", "F"], ["Rotate", "rotate", "R"], ["Swap\u2026", "swap", "S"]],
        top: [["Flip", "flip", "F"], ["Rotate", "rotate", "R"], ["Swap\u2026", "swap", "S"]],
        centre: [["Rotate", "rotate", "R"], ["Swap\u2026", "swap", "S"]],
        columns: [["Narrower", "colresize -conf", "\u2212"], ["Wider", "colresize +conf", "+"], ["Rotate", "rotate", "R"], ["Swap\u2026", "swap", "S"]],
        single: [["Previous", "cycleprev"], ["Next", "cyclenext"]],
        float: [["Cascade", "cascade", "C"], ["Grid", "grid", "G"]]
    })
    readonly property bool hasMain: Layouts.hasMain(current)

    property Item home: null       // the window title: where the panel goes when opened without the pointer
    property string hoverKey: ""   // the arrangement under the pointer
    property int hoverBox: -1      // the window under the pointer, in the one in use
    property bool showKeys: false  // the list of keys is folded out; remembered

    // One line under the pictures: what a click where the pointer is would do,
    // or else what the arrangement in use is.
    readonly property string hint: {
        if (hoverBox >= 0 && hoverBox < actual.length)
            return !hasMain ? "Click to give this window the focus"
                : hoverBox === mainBox ? "This is the main window" : "Click to make this the main window";
        if (hoverKey !== "" && hoverKey !== current)
            return Layouts.option(hoverKey).detail;
        if (actual.length > 1 && current !== "single")
            return hasMain ? "Click a window in the picture to make it main" : "Click a window in the picture to focus it";
        return Layouts.option(current).detail;
    }

    // The keys that move windows about, so they need not be remembered: first
    // those of the arrangement in use, then those that work in all of them.
    // Written out by hand from the binds in hypr/hyprland.lua, as Hyprland
    // does not say what a bind in Lua does. Keep the two in step.
    readonly property var keys: ({
        tiles: [["Super J", "Flip split"], ["Super Shift J", "Swap sides"], ["Super P", "Keep the window's own size"]]
    })
    readonly property var commonKeys: [
        ["Super ]", "This panel"],
        ["Super A", "Swap two windows by their numbers"],
        ["Super (Shift) R", "Swap with the next (previous)"],
        ["Super Shift \u2190\u2191\u2193\u2192", "Swap with the neighbour there"],
        ["Alt \u2212 / =", "Narrower / wider"],
        ["Alt Shift \u2212 / =", "Shorter / taller"],
        ["Super F", "Fullscreen"],
        ["Super drag", "Move; right button resizes"],
        ["Alt ` / Alt Shift `", "Hold: move / resize with the pointer (laptop)"]
    ]

    // Where the windows of this workspace are now, as parts of the screen's
    // free area: [x, y, w, h, focused, address]. Empty until Hyprland has told.
    readonly property var actual: {
        const m = monitor, r = m?.lastIpcObject?.reserved ?? [0, 0, 0, 0];
        if (!m || !(m.scale > 0))
            return [];
        const w = m.width / m.scale - r[0] - r[2], h = m.height / m.scale - r[1] - r[3];
        const out = [];
        for (const t of ws?.toplevels.values ?? []) {
            const ipc = t.lastIpcObject;
            if ((ipc.floating && !floats) || !ipc.at || !ipc.size)
                continue;
            out.push([(ipc.at[0] - m.x - r[0]) / w, (ipc.at[1] - m.y - r[1]) / h, ipc.size[0] / w, ipc.size[1] / h, t.activated, ipc.address]);
        }
        return out;
    }
    // the main window is not told either: it is the largest
    readonly property int mainBox: {
        let best = -1;
        for (let i = 0; i < actual.length; i++)
            if (best < 0 || actual[i][2] * actual[i][3] > actual[best][2] * actual[best][3] + 0.001)
                best = i;
        return hasMain ? best : -1;
    }

    function act(what) {
        if (what === "swap") {
            // the swap mode (Swap.qml) takes over the screen
            close();
            Desk.swapRequested();
        } else if (what === "flip")
            Layouts.flip(wsId);
        else if (what === "rotate")
            Layouts.cycle(wsId);
        else if (what === "cascade" || what === "grid")
            Layouts.arrange(what);
        else
            Layouts.tell(what);
    }

    function toggleKeys() {
        showKeys = !showKeys;
        store.setText(JSON.stringify({ keys: showKeys }));
    }

    function pick(index) {
        const box = actual[index];
        if (!box || (hasMain && index === mainBox))
            return;
        Layouts.pick(box[5], hasMain);
    }

    // where a layout puts n windows, as parts of a unit square: [x, y, w, h]
    function boxes(key, n) {
        const out = [];
        if (key === "tiles") {
            let x = 0, y = 0, w = 1, h = 1;
            for (let i = 0; i < n; i++) {
                if (i === n - 1) {
                    out.push([x, y, w, h]);
                } else if (w * 1.6 >= h) {
                    out.push([x, y, w / 2, h]);
                    x += w / 2;
                    w /= 2;
                } else {
                    out.push([x, y, w, h / 2]);
                    y += h / 2;
                    h /= 2;
                }
            }
        } else if (key === "main" || (key === "centre" && n < 3)) {
            out.push([0, 0, n > 1 ? 0.56 : 1, 1]);
            for (let i = 1; i < n; i++)
                out.push([0.56, (i - 1) / (n - 1), 0.44, 1 / (n - 1)]);
        } else if (key === "top") {
            out.push([0, 0, 1, n > 1 ? 0.56 : 1]);
            for (let i = 1; i < n; i++)
                out.push([(i - 1) / (n - 1), 0.56, 1 / (n - 1), 0.44]);
        } else if (key === "centre") {
            out.push([0.26, 0, 0.48, 1]);
            const right = Math.ceil((n - 1) / 2), left = n - 1 - right;
            for (let i = 0; i < right; i++)
                out.push([0.74, i / right, 0.26, 1 / right]);
            for (let i = 0; i < left; i++)
                out.push([0, i / left, 0.26, 1 / left]);
        } else if (key === "float") {
            // wherever they were put, over one another
            const spots = [[0.04, 0.3, 0.5, 0.62], [0.5, 0.04, 0.46, 0.5], [0.22, 0.1, 0.42, 0.52], [0.36, 0.4, 0.5, 0.56]];
            for (let i = 0; i < n; i++)
                out.push(spots[i % 4].map((v, at) => at < 2 ? v + 0.03 * Math.floor(i / 4) : v));
        } else if (key === "columns") {
            // the last one runs off the edge
            for (let i = 0; i < n; i++)
                out.push([i * 0.42, 0, 0.42, 1]);
        } else {
            // one at a time: the others wait behind
            for (let i = n - 1; i >= 0; i--)
                out.push([i * 0.05, 0, 1 - (n - 1) * 0.05, 1 - i * 0.07]);
        }
        return out;
    }

    panelWidth: 440
    onOpening: {
        hoverKey = "";
        hoverBox = -1;
        Hyprland.refreshToplevels();
    }

    // F, R and ? belong to the panel for as long as it is here
    onShownChanged: Quickshell.execDetached(["hyprctl", "dispatch", 'hl.dsp.submap("' + (shown ? "arrange" : "reset") + '")'])

    // the swap mode takes the screen and the keys: out of its way
    Connections {
        target: Desk

        function onSwapOpened() {
            root.close();
        }
    }

    Connections {
        target: Layouts

        function onKeysRequested() {
            if (root.shown)
                root.toggleKeys();
        }

        // from the launcher or a key: open and stay, under the window title
        function onPanelRequested() {
            if (root.bar.screen !== Desk.screen)
                return;
            if (root.shown)
                root.close();
            else
                root.click(root.home);
        }

        function onCloseRequested() {
            root.close();
        }
    }

    // Hyprland only reports window geometry when asked
    Timer {
        interval: 400
        repeat: true
        running: root.shown
        onTriggered: Hyprland.refreshToplevels()
    }

    FileView {
        id: store
        path: Quickshell.statePath("layout-panel.json")
        printErrors: false
        onLoaded: {
            try {
                root.showKeys = JSON.parse(text()).keys === true;
            } catch (e) {}
        }
    }

    Item {
        width: parent.width
        height: 40

        Column {
            anchors.verticalCenter: parent.verticalCenter
            spacing: 2

            Text {
                text: "Arrange " + Desk.workspaceName(root.wsId).toLowerCase()
                textFormat: Text.PlainText
                color: Theme.text
                font.family: Theme.font
                font.pixelSize: Theme.fontSize + 2
            }

            Text {
                text: root.count === 0 ? "No windows yet" : root.count === 1 ? "1 window" : root.count + " windows"
                color: Theme.dim
                font.family: Theme.font
                font.pixelSize: Theme.fontSize - 3
            }
        }
    }

    Grid {
        id: grid

        width: parent.width
        columns: 3
        spacing: 8

        Repeater {
            model: Layouts.options

            Box {
                id: tile

                required property var modelData
                required property int index
                readonly property bool on: modelData.key === root.current
                // The one in use shows the windows where they are and takes
                // clicks on them. The others are sketches, of four windows at
                // least: with fewer, most arrangements look the same. "One at
                // a time" hides all but one, so it is always a sketch.
                readonly property bool real: on && modelData.key !== "single" && root.actual.length > 1
                readonly property var parts: real ? root.actual : root.boxes(modelData.key, Math.max(4, Math.min(8, root.count)))

                width: (grid.width - 16) / 3
                height: 112
                radius: Style.radiusMid
                color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, on ? 0.1 : area.containsMouse ? 0.12 : 0.06)
                border.color: Theme.border
                border.width: on ? 2 : 0
                Behavior on color { ColorAnimation { duration: 120 } }

                MouseArea {
                    id: area
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: tile.on ? Qt.ArrowCursor : Qt.PointingHandCursor
                    onContainsMouseChanged: {
                        if (containsMouse)
                            root.hoverKey = tile.modelData.key;
                        else if (root.hoverKey === tile.modelData.key)
                            root.hoverKey = "";
                    }
                    onClicked: {
                        if (!tile.on)
                            Layouts.apply(root.wsId, tile.modelData.key);
                    }
                }

                Item {
                    id: picture

                    x: 14
                    y: 12
                    width: parent.width - 28
                    height: 62
                    clip: true

                    Repeater {
                        model: tile.parts

                        Box {
                            id: part

                            required property var modelData
                            required property int index
                            readonly property bool single: tile.modelData.key === "single"
                            // bright: the focused window, or in a sketch the first
                            readonly property bool lit: single || (tile.real ? modelData[4] === true : index === 0)
                            readonly property bool hovered: tile.real && root.hoverBox === index

                            x: modelData[0] * picture.width + 1.5
                            y: modelData[1] * picture.height + 1.5
                            width: modelData[2] * picture.width - 3
                            height: modelData[3] * picture.height - 3
                            radius: Style.soft ? 3 : 0
                            color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, lit ? 0.85 : hovered ? 0.6 : tile.on ? 0.4 : 0.32)
                            border.color: single ? Theme.raised : Theme.border
                            border.width: single ? 1 : hovered ? 2 : 0
                            opacity: single && index < tile.parts.length - 1 ? 0.45 : 1
                            Behavior on color { ColorAnimation { duration: 100 } }

                            MouseArea {
                                anchors.fill: parent
                                anchors.margins: -1.5
                                enabled: tile.real
                                visible: tile.real
                                hoverEnabled: true
                                cursorShape: root.hasMain && part.index === root.mainBox ? Qt.ArrowCursor : Qt.PointingHandCursor
                                onContainsMouseChanged: {
                                    if (containsMouse)
                                        root.hoverBox = part.index;
                                    else if (root.hoverBox === part.index)
                                        root.hoverBox = -1;
                                }
                                onClicked: root.pick(part.index)
                            }
                        }
                    }
                }

                // its key (the "arrange" submap again) and its name
                Row {
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: 10
                    spacing: 7

                    Text {
                        text: tile.index + 1
                        color: Theme.border
                        font.family: Theme.font
                        font.pixelSize: Theme.fontSize - 3
                    }

                    Text {
                        text: tile.modelData.name
                        color: Theme.text
                        opacity: tile.on ? 1 : 0.8
                        font.family: Theme.font
                        font.pixelSize: Theme.fontSize - 3
                    }
                }
            }
        }
    }

    // what a click would do, or what the arrangement in use is
    Text {
        width: parent.width
        height: 18
        verticalAlignment: Text.AlignVCenter
        text: root.hint
        elide: Text.ElideRight
        color: root.hoverBox >= 0 || (root.hoverKey !== "" && root.hoverKey !== root.current) ? Theme.text : Theme.dim
        opacity: 0.85
        font.family: Theme.font
        font.pixelSize: Theme.fontSize - 3
    }

    // what can be done in the arrangement in use, and at the end the keys
    Item {
        width: parent.width
        height: 28

        Row {
            anchors.verticalCenter: parent.verticalCenter
            spacing: 4

            Repeater {
                model: root.extras[root.current] ?? []

                Box {
                    id: chip

                    required property var modelData
                    readonly property bool able: root.count > 1

                    width: chipText.implicitWidth + 20
                    height: 28
                    radius: Style.pill(height)
                    color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, able && chipArea.pressed ? 0.22 : able && chipArea.containsMouse ? 0.14 : 0.07)
                    opacity: able ? 1 : 0.4
                    Behavior on color { ColorAnimation { duration: 100 } }

                    Row {
                        id: chipText
                        anchors.centerIn: parent
                        spacing: 6

                        Text {
                            visible: text !== ""
                            text: chip.modelData[2] ?? ""
                            color: Theme.border
                            font.family: Theme.font
                            font.pixelSize: Theme.fontSize - 3
                        }

                        Text {
                            text: chip.modelData[0]
                            color: Theme.text
                            opacity: 0.85
                            font.family: Theme.font
                            font.pixelSize: Theme.fontSize - 3
                        }
                    }

                    MouseArea {
                        id: chipArea
                        anchors.fill: parent
                        hoverEnabled: true
                        enabled: chip.able
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.act(chip.modelData[1])
                    }
                }
            }
        }

        Box {
            id: keysChip

            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            width: keysText.implicitWidth + 20
            height: 28
            radius: Style.pill(height)
            color: root.showKeys ? Qt.rgba(Theme.border.r, Theme.border.g, Theme.border.b, 0.6)
                                 : Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, keysArea.containsMouse ? 0.14 : 0.07)
            Behavior on color { ColorAnimation { duration: 100 } }

            Row {
                id: keysText
                anchors.centerIn: parent
                spacing: 6

                Text {
                    text: "?"
                    color: root.showKeys ? Theme.text : Theme.border
                    font.family: Theme.font
                    font.pixelSize: Theme.fontSize - 3
                }

                Text {
                    text: "Keys"
                    color: Theme.text
                    opacity: root.showKeys ? 1 : 0.7
                    font.family: Theme.font
                    font.pixelSize: Theme.fontSize - 3
                }
            }

            MouseArea {
                id: keysArea
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.toggleKeys()
            }
        }
    }

    Rectangle {
        visible: root.showKeys
        width: parent.width
        height: 1
        color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.12)
    }

    Column {
        visible: root.showKeys
        width: parent.width
        spacing: 5

        Repeater {
            model: (root.keys[root.current] ?? []).concat(root.commonKeys)

            Item {
                id: line

                required property var modelData

                width: parent.width
                height: 18

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: line.modelData[0]
                    color: Theme.text
                    opacity: 0.8
                    font.family: Theme.font
                    font.pixelSize: Theme.fontSize - 3
                }

                Text {
                    x: 150
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width - x
                    text: line.modelData[1]
                    elide: Text.ElideRight
                    color: Theme.dim
                    font.family: Theme.font
                    font.pixelSize: Theme.fontSize - 3
                }
            }
        }
    }
}
