import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland

// Show the desktop: the windows of the workspace on screen slide aside to the
// nearest edge, where a strip of each stays in view, and the wallpaper is
// left. The windows themselves do not move: this is a picture of them laid
// over the screen, below the bar. A click on the wallpaper, any key, or
// pinching back brings them home; a click on a strip goes to that window.
// Opened by spreading four fingers (see the Quickshell block in hyprland.lua).
PanelWindow {
    id: root

    property bool open: false
    property bool ready: false   // the pictures of the windows have arrived
    property real away: 0        // 0: the windows are home, 1: aside
    property var wins: []        // the windows shown, as they were when it opened
    property var hovered: null

    // What Hyprland draws round a window, asked for each time this opens, so
    // that the pictures have the corners, the border and the shadow of the
    // windows they stand for.
    property real rounding: 0
    property int borderSize: 0
    property color activeBorder: Theme.border
    property color inactiveBorder: Theme.dim
    property bool shadows: false
    // a tiled window alone on its workspace has no border (see hyprland.lua)
    readonly property bool alone: wins.filter(t => !(t?.lastIpcObject?.floating ?? false)).length === 1

    readonly property var monitor: Hyprland.monitorFor(screen)
    readonly property int strip: 28   // how much of a window stays in view
    // the bar keeps its room, so this starts below it (or beside it)
    readonly property real offX: 0
    readonly property real offY: (screen?.height ?? height) - height

    function show() {
        if (open || !monitor || monitor.activeWorkspace?.hasFullscreen)
            return;
        const special = monitor.lastIpcObject?.specialWorkspace?.name ?? "";
        const on = monitor.activeWorkspace?.id;
        wins = Hyprland.toplevels.values.filter(t => t.workspace && (t.workspace.id === on || (special !== "" && t.workspace.name === special)));
        Hyprland.refreshToplevels();
        look.running = true;
        hovered = null;
        ready = wins.length === 0;
        open = true;
        patience.restart();
    }

    function hide() {
        open = false;
    }

    // one of the pictures came: the rest are a moment behind at most
    function arrived() {
        if (open && !ready)
            settle.restart();
    }

    screen: Desk.screen
    visible: open || away > 0
    color: "transparent"
    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "quickshell:desktop"
    WlrLayershell.keyboardFocus: open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    onVisibleChanged: {
        if (!visible) {
            ready = false;
            wins = [];
        }
    }

    Behavior on away { NumberAnimation { duration: 420; easing.type: Easing.OutCubic } }
    Binding on away {
        value: root.open && root.ready ? 1 : 0
    }

    IpcHandler {
        target: "desktop"

        function open(): void {
            root.show();
        }

        function close(): void {
            root.hide();
        }

        function toggle(): void {
            root.open ? root.hide() : root.show();
        }
    }

    Process {
        id: look
        command: ["hyprctl", "--batch", ["decoration:rounding", "general:border_size", "general:col.active_border",
            "general:col.inactive_border", "decoration:shadow:enabled"].map(o => "j/getoption " + o).join(" ; ")]
        stdout: StdioCollector {
            onStreamFinished: {
                const got = {};
                for (const part of text.split(/\n\s*\n/)) {
                    try {
                        const o = JSON.parse(part);
                        got[o.option] = o.int ?? o.bool ?? o.gradient;
                    } catch (e) {}
                }
                // a gradient is told as "aarrggbb aarrggbb 45deg": the first colour does
                const colour = (g, or) => /^[0-9a-f]{8}\b/i.test(g ?? "") ? "#" + g.slice(0, 8) : or;
                root.rounding = got["decoration:rounding"] ?? 0;
                root.borderSize = got["general:border_size"] ?? 0;
                root.activeBorder = colour(got["general:col.active_border"], Theme.border);
                root.inactiveBorder = colour(got["general:col.inactive_border"], Theme.dim);
                root.shadows = got["decoration:shadow:enabled"] === true;
            }
        }
    }

    Timer {
        id: settle
        interval: 50
        onTriggered: root.ready = true
    }

    // a window that never sends its picture must not hold the rest up
    Timer {
        id: patience
        interval: 300
        onTriggered: root.ready = true
    }

    // going to another workspace leaves this behind
    Connections {
        target: root.monitor

        function onActiveWorkspaceChanged() {
            root.hide();
        }
    }

    Item {
        anchors.fill: parent
        clip: true
        // nothing of ours is seen until the pictures are there: the first
        // frame then looks just like the screen it covers
        opacity: root.ready ? 1 : 0
        focus: true
        Keys.onPressed: event => {
            root.hide();
            event.accepted = true;
        }

        // the wallpaper, where the one underneath is
        Image {
            x: -root.offX
            y: -root.offY
            width: root.screen?.width ?? 0
            height: root.screen?.height ?? 0
            source: Theme.wallpaper ? "file://" + Theme.wallpaper : ""
            sourceSize.width: Math.round(width * (root.monitor?.scale ?? 1))
            sourceSize.height: Math.round(height * (root.monitor?.scale ?? 1))
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
        }

        MouseArea {
            anchors.fill: parent
            onClicked: root.hide()
        }

        Repeater {
            model: root.wins

            Item {
                id: win

                required property var modelData   // a HyprlandToplevel
                readonly property var ipc: modelData?.lastIpcObject ?? ({})
                readonly property bool placed: ipc.at !== undefined && ipc.size !== undefined
                readonly property real homeX: placed ? ipc.at[0] - (root.monitor?.x ?? 0) - root.offX : 0
                readonly property real homeY: placed ? ipc.at[1] - (root.monitor?.y ?? 0) - root.offY : 0
                // where its middle is, from the middle of the screen: -0.5 to 0.5
                readonly property real cx: (homeX + width / 2) / root.width - 0.5
                readonly property real cy: (homeY + height / 2) / root.height - 0.5
                // It leaves by the edge it is nearest to; one in the middle goes up, behind the bar.
                readonly property bool middle: Math.abs(cx) < 0.03 && Math.abs(cy) < 0.03
                readonly property bool sideways: !middle && Math.abs(cx) >= Math.abs(cy)
                readonly property real awayX: !sideways ? homeX : cx > 0 ? root.width - root.strip : root.strip - width
                readonly property real awayY: sideways ? homeY : cy > 0 && !middle ? root.height - root.strip : root.strip - height

                visible: placed
                x: homeX + (awayX - homeX) * root.away
                y: homeY + (awayY - homeY) * root.away
                width: placed ? ipc.size[0] : 0
                height: placed ? ipc.size[1] : 0
                // fullscreen over floating over tiled, most recently focused on top
                z: 10 + (ipc.floating ? 1 : 0) - (ipc.focusHistoryID ?? 0) / 1000

                readonly property int edge: root.alone && !ipc.floating ? 0 : root.borderSize

                RectangularShadow {
                    visible: root.shadows
                    anchors.fill: parent
                    z: -1
                    blur: 24
                    radius: root.rounding
                    color: Qt.rgba(0, 0, 0, 0.33)
                }

                // Hyprland's border lies outside the window
                Rectangle {
                    visible: win.edge > 0
                    anchors.fill: parent
                    anchors.margins: -win.edge
                    radius: root.rounding > 0 ? root.rounding + win.edge : 0
                    color: "transparent"
                    border.color: win.modelData?.activated ? root.activeBorder : root.inactiveBorder
                    border.width: win.edge
                }

                Clip {
                    anchors.fill: parent
                    radius: root.rounding

                    Rectangle {
                        anchors.fill: parent
                        color: Theme.base
                    }

                    ScreencopyView {
                        anchors.fill: parent
                        captureSource: win.modelData?.wayland ?? null
                        live: root.visible
                        onHasContentChanged: root.arrived()
                    }
                }

                Rectangle {
                    anchors.fill: parent
                    radius: root.rounding
                    color: "transparent"
                    border.color: Theme.border
                    border.width: 2
                    opacity: root.hovered === win.modelData && root.away > 0.5 ? 1 : 0
                    Behavior on opacity { NumberAnimation { duration: 120 } }
                }

                MouseArea {
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onEntered: root.hovered = win.modelData
                    onExited: {
                        if (root.hovered === win.modelData)
                            root.hovered = null;
                    }
                    onClicked: {
                        const to = win.modelData;
                        root.hide();
                        if (to)
                            Desk.focusWindow(to);
                    }
                }
            }
        }
    }
}
