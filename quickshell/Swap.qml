import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland

// Swap mode: every tiled window of the workspace gets a number. Press one,
// then another, and the two change places.
//   1-9, 0        pick a window (0 is the tenth); a click on it does the same
//   the same again, or backspace   let go of the first one
//   esc / right click              never mind
PanelWindow {
    id: root

    property bool open: false
    property var windows: []    // { address, x, y, width, height, title }, in reading order
    property int first: -1      // the one picked so far

    readonly property var monitor: Hyprland.monitorFor(screen)

    function show() {
        if (open || probe.running)
            return;
        probe.running = true;
    }

    function close() {
        open = false;
        first = -1;
    }

    function toggle() {
        if (open)
            close();
        else
            show();
    }

    // Hyprland's list of windows, cut down to the tiled ones showing here
    function load(clients) {
        const m = monitor, ws = m?.activeWorkspace?.id ?? 0;
        if (!m)
            return;
        const here = clients.filter(c => c.workspace.id === ws && c.mapped && !c.hidden && !c.floating);
        // a window that fills the screen cannot be swapped, and hides the rest
        if (here.some(c => c.fullscreen > 0))
            return;
        const w = m.width / m.scale, h = m.height / m.scale;
        const list = [];
        for (const c of here) {
            // the part of it that is on the screen ("Columns" runs off the edge)
            const x = Math.max(0, c.at[0] - m.x), y = Math.max(0, c.at[1] - m.y);
            const right = Math.min(w, c.at[0] - m.x + c.size[0]), bottom = Math.min(h, c.at[1] - m.y + c.size[1]);
            if (right - x < 40 || bottom - y < 40)
                continue;
            // "One at a time" stacks them all in one place: only the top one shows
            if (list.some(o => Math.abs(o.x - x) < 4 && Math.abs(o.y - y) < 4))
                continue;
            list.push({ address: c.address, x: x, y: y, width: right - x, height: bottom - y, title: c.title });
        }
        if (list.length < 2)
            return;
        // left to right, and top to bottom within a column
        list.sort((a, b) => Math.abs(a.x - b.x) > 8 ? a.x - b.x : a.y - b.y);
        windows = list.slice(0, 10);
        first = -1;
        open = true;
        Desk.swapOpened();
    }

    function pick(index) {
        if (index < 0 || index >= windows.length)
            return;
        if (first < 0) {
            first = index;
        } else if (first === index) {
            first = -1;
        } else {
            const a = windows[first].address, b = windows[index].address;
            close();
            Quickshell.execDetached(["hyprctl", "dispatch", 'hl.dsp.window.swap({ window = "address:' + a + '", target = "address:' + b + '" })']);
        }
    }

    screen: Desk.screen
    visible: open
    color: "transparent"
    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "quickshell:swap"
    WlrLayershell.keyboardFocus: open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    IpcHandler {
        target: "swap"

        function toggle(): void {
            root.toggle();
        }

        function close(): void {
            root.close();
        }

        // for testing without a keyboard: a window's number, as on screen
        function pick(number: int): void {
            root.pick(number === 0 ? 9 : number - 1);
        }
    }

    Connections {
        target: Desk

        function onSwapRequested() {
            root.show();
        }
    }

    Process {
        id: probe
        command: ["hyprctl", "-j", "clients"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    root.load(JSON.parse(text));
                } catch (e) {}
            }
        }
    }

    Item {
        anchors.fill: parent
        focus: true
        Keys.onPressed: event => {
            const digit = "1234567890".indexOf(event.text);
            if (event.key === Qt.Key_Escape)
                root.close();
            else if (event.key === Qt.Key_Backspace)
                root.first = -1;
            else if (event.text !== "" && digit >= 0)
                root.pick(digit);
            event.accepted = true;
        }

        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            onClicked: root.close()
        }

        Repeater {
            model: root.windows

            Item {
                id: pane

                required property var modelData
                required property int index
                readonly property bool picked: root.first === index
                readonly property real size: Math.max(44, Math.min(96, Math.min(width, height) * 0.4))

                x: modelData.x
                y: modelData.y
                width: modelData.width
                height: modelData.height

                // a wash over the window, so the number stands out; the picked
                // one is tinted instead
                Box {
                    anchors.fill: parent
                    radius: Style.radius
                    color: pane.picked ? Qt.rgba(Theme.border.r, Theme.border.g, Theme.border.b, 0.3)
                                       : Qt.rgba(Theme.base.r, Theme.base.g, Theme.base.b, paneArea.containsMouse ? 0.3 : 0.45)
                    border.color: Theme.border
                    border.width: pane.picked ? 3 : 0
                    Behavior on color { ColorAnimation { duration: 120 } }
                }

                Column {
                    anchors.centerIn: parent
                    spacing: 10

                    Box {
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: pane.size
                        height: pane.size
                        radius: Style.pill(height)
                        color: pane.picked ? Theme.border : Theme.base
                        border.color: Theme.border
                        border.width: 2
                        scale: pane.picked ? 1.1 : 1
                        Behavior on scale { NumberAnimation { duration: 140; easing.type: Easing.OutBack } }
                        Behavior on color { ColorAnimation { duration: 120 } }

                        Text {
                            anchors.centerIn: parent
                            text: pane.index === 9 ? "0" : pane.index + 1
                            color: pane.picked ? Theme.base : Theme.text
                            font.family: Theme.font
                            font.pixelSize: pane.size * 0.5
                            font.bold: true
                        }
                    }

                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        visible: pane.height > 150
                        width: Math.min(implicitWidth, pane.width - 40)
                        text: pane.picked ? "swap with…" : pane.modelData.title
                        textFormat: Text.PlainText
                        elide: Text.ElideRight
                        color: Theme.text
                        opacity: pane.picked ? 1 : 0.75
                        font.family: Theme.font
                        font.pixelSize: Theme.fontSize - 2
                    }
                }

                MouseArea {
                    id: paneArea
                    anchors.fill: parent
                    hoverEnabled: true
                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                    cursorShape: Qt.PointingHandCursor
                    onClicked: mouse => mouse.button === Qt.RightButton ? root.close() : root.pick(pane.index)
                }
            }
        }

        // what to do, at the bottom of the screen
        Box {
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 28
            width: help.implicitWidth + 36
            height: 36
            radius: Style.pill(height)
            color: Style.surface
            border.color: Style.outline
            border.width: 1

            Text {
                id: help
                anchors.centerIn: parent
                text: root.first < 0 ? "Swap: press a window's number · Esc cancels"
                                     : "Now the window to swap it with · Backspace lets go"
                color: Theme.text
                opacity: 0.85
                font.family: Theme.font
                font.pixelSize: Theme.fontSize - 2
            }
        }
    }
}
