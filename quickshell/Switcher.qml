import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland

// Alt-Tab: live thumbnails of every window, most recently used first.
// Hyprland binds drive it over IPC (see the Quickshell block in hyprland.lua):
// Alt+Tab steps forward, Alt+Shift+Tab back, releasing Alt switches.
// Alt+Q closes the highlighted window; the switcher stays for the rest.
PanelWindow {
    id: root

    property bool open: false
    property bool shown: false   // lags open slightly, so a quick tap switches without flashing the panel
    property var list: []
    property int index: 0

    readonly property int gap: 16
    readonly property int pad: 20
    readonly property int labelHeight: 30
    readonly property real maxWidth: (screen?.width ?? 1920) - 200
    readonly property real aspectSum: list.reduce((sum, win) => sum + aspect(win), 0)
    // shrink the cards when there are too many windows to fit at full size
    readonly property real cardHeight: Math.max(60, Math.min(190, (maxWidth - 2 * pad - gap * (list.length - 1)) / Math.max(1, aspectSum)))

    function aspect(win) {
        const size = win.lastIpcObject.size;
        return size && size[1] > 0 ? Math.max(0.6, Math.min(2.2, size[0] / size[1])) : 1.6;
    }

    function step(delta) {
        if (!open) {
            list = Desk.windows.slice();
            if (list.length === 0)
                return;
            index = 0;
            open = true;
            Hyprland.refreshToplevels();
            showDelay.restart();
        }
        index = (index + delta + list.length) % list.length;
    }

    function commit() {
        if (!open)
            return;
        const win = list[index];
        close();
        if (win)
            Desk.focusWindow(win);
    }

    // Close the highlighted window. The one after it takes its place; with
    // none left the switcher goes too.
    function quit() {
        const win = open ? list[index] : null;
        if (!win)
            return;
        Desk.dispatch('hl.dsp.window.close({ window = "address:0x' + win.address.replace(/^0x/, "") + '" })');
        const rest = list.filter(w => w !== win);
        if (rest.length === 0)
            return close();
        list = rest;
        index = Math.min(index, rest.length - 1);
    }

    function close() {
        showDelay.stop();
        open = false;
        shown = false;
    }

    screen: Desk.screen
    visible: shown || box.opacity > 0
    color: "transparent"
    // room around the panel for its shadow
    readonly property int room: shadow.reach
    implicitWidth: box.width + 2 * room
    implicitHeight: box.height + 2 * room
    mask: Region { item: box }
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "quickshell:switcher"
    // No keyboard focus: Hyprland hands focus back to the old window when a
    // focused panel closes, which would undo the switch. The Hyprland binds
    // do all the key handling instead.
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    IpcHandler {
        target: "switcher"

        function next(): void {
            root.step(1);
        }

        function prev(): void {
            root.step(-1);
        }

        function commit(): void {
            root.commit();
        }

        function cancel(): void {
            root.close();
        }

        // from the Hyprland binds, which number what they send
        function act(what: string, number: int): void {
            root.receive(what, number);
        }
    }

    // Two messages sent close together can arrive the wrong way round (each
    // is a process of its own): one that comes ahead of its turn waits for
    // the ones before it, though not for long, should one have been lost.
    property int taken: 0          // the number of the last message acted on
    property var waiting: ({})     // number -> what, for those ahead of their turn

    function receive(what, number) {
        if (number <= taken) {
            // Hyprland began counting again (its config was reloaded)
            taken = number - 1;
            waiting = {};
        }
        waiting[number] = what;
        drain(false);
    }

    function drain(all) {
        const numbers = Object.keys(waiting).map(Number).sort((a, b) => a - b);
        for (const number of numbers) {
            if (!all && number !== taken + 1)
                break;
            const what = waiting[number];
            delete waiting[number];
            taken = number;
            if (what === "next")
                step(1);
            else if (what === "prev")
                step(-1);
            else if (what === "commit")
                commit();
            else if (what === "quit")
                quit();
            else
                close();
        }
        if (Object.keys(waiting).length)
            overdue.restart();
        else
            overdue.stop();
    }

    Timer {
        id: overdue
        interval: 250
        onTriggered: root.drain(true)
    }

    Timer {
        id: showDelay
        interval: 90
        onTriggered: root.shown = root.open
    }

    Box {
        id: box

        x: root.room
        y: root.room
        width: cards.width + 2 * root.pad
        height: cards.height + 2 * root.pad - 6
        radius: Style.radiusLarge
        color: Style.surface
        border.color: Style.outline
        border.width: 1
        opacity: root.shown ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 90 } }

        Shadow {
            id: shadow
            depth: 3
        }

        Row {
            id: cards

            x: root.pad
            y: root.pad
            spacing: root.gap

            Repeater {
                model: root.open || root.visible ? root.list : []

                Column {
                    id: card

                    required property var modelData   // a HyprlandToplevel
                    required property int index
                    readonly property bool current: index === root.index

                    Item {
                        width: Math.round(root.cardHeight * root.aspect(card.modelData))
                        height: Math.round(root.cardHeight)

                        // the selected window comes forward
                        Shadow {
                            depth: card.current ? 1.6 : 0.5
                            radius: Style.radiusSmall
                        }

                        Clip {
                            anchors.fill: parent
                            radius: Style.radiusSmall

                            Rectangle {
                                anchors.fill: parent
                                color: Qt.darker(Theme.base, 1.3)
                            }

                            ScreencopyView {
                                anchors.fill: parent
                                captureSource: card.modelData.wayland
                                live: root.visible
                                layer.enabled: hasContent
                                layer.textureSize: sourceSize
                                layer.mipmap: true
                                layer.smooth: true
                            }

                            // the windows not selected sit back a little
                            Rectangle {
                                anchors.fill: parent
                                color: Theme.raised
                                opacity: card.current ? 0 : 0.3
                                Behavior on opacity { NumberAnimation { duration: 100 } }
                            }
                        }

                        Box {
                            anchors.fill: parent
                            anchors.margins: -4
                            radius: Style.soft ? Style.radiusSmall + 4 : 0
                            color: "transparent"
                            border.color: Theme.border
                            border.width: 2
                            opacity: card.current ? 1 : 0
                            Behavior on opacity { NumberAnimation { duration: 100 } }
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                root.index = card.index;
                                root.commit();
                            }
                        }
                    }

                    Text {
                        width: parent.width
                        height: root.labelHeight
                        verticalAlignment: Text.AlignBottom
                        text: Desk.workspaceIcon(card.modelData.workspace?.id ?? -1) + "  " + card.modelData.title
                        textFormat: Text.PlainText
                        elide: Text.ElideRight
                        color: card.current ? Theme.text : Theme.dim
                        font.family: Theme.font
                        font.pixelSize: Theme.fontSize - 2
                    }
                }
            }
        }
    }
}
