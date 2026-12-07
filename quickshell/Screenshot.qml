import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland

// Screenshot tool. The screen is frozen first, so menus and tooltips stay as
// they were, and the picture is cut from that still.
//   drag          a region
//   click         the window under the pointer
//   w             the focused window
//   enter         the whole screen
//   tab           what happens next: copy and save, or open in the editor (satty)
//   esc / right click   never mind
PanelWindow {
    id: root

    property bool open: false
    property string then: "copy"            // copy | edit | html (see shot.sh)
    property point at: Qt.point(-1, -1)     // the pointer
    property point from: Qt.point(0, 0)     // where a drag began
    property bool pressed: false
    property bool dragging: false

    readonly property var thens: ({ copy: "copy and save", edit: "open in the editor", html: "editor, copies as HTML" })
    readonly property string dir: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/quickshell-shot"
    readonly property string frozen: dir + "/frozen.ppm"
    readonly property var monitor: Hyprland.monitorFor(screen)
    // picture pixels per point on screen
    readonly property real k: still.implicitWidth > 0 && width > 0 ? still.implicitWidth / width : 1

    // the windows showing here, the ones on top first
    readonly property var windows: {
        const list = [];
        for (const t of monitor?.activeWorkspace?.toplevels.values ?? []) {
            const ipc = t.lastIpcObject;
            if (ipc.at === undefined || ipc.size === undefined)
                continue;
            const x = Math.max(0, ipc.at[0] - (monitor?.x ?? 0));
            const y = Math.max(0, ipc.at[1] - (monitor?.y ?? 0));
            list.push({
                title: t.title,
                x: x,
                y: y,
                width: Math.min(width - x, ipc.at[0] - (monitor?.x ?? 0) + ipc.size[0] - x),
                height: Math.min(height - y, ipc.at[1] - (monitor?.y ?? 0) + ipc.size[1] - y),
                focused: t === Hyprland.activeToplevel,
                rank: (ipc.fullscreen ? 0 : ipc.floating ? 1000 : 2000) + (ipc.focusHistoryID ?? 0)
            });
        }
        return list.sort((a, b) => a.rank - b.rank);
    }
    readonly property var hovered: dragging || at.x < 0 ? null
        : windows.find(w => at.x >= w.x && at.x < w.x + w.width && at.y >= w.y && at.y < w.y + w.height) ?? null
    // what would be taken now: the dragged region, else the window under the pointer
    readonly property var chosen: dragging
        ? { x: Math.min(from.x, at.x), y: Math.min(from.y, at.y), width: Math.abs(at.x - from.x), height: Math.abs(at.y - from.y) }
        : hovered

    function show(mode) {
        if (open || freeze.running)
            return;
        then = mode;
        pressed = false;
        dragging = false;
        at = Qt.point(-1, -1);
        Hyprland.refreshToplevels();
        freeze.running = true;
    }

    // without taking anything: the still goes too
    function close() {
        Quickshell.execDetached(["rm", "-f", frozen]);
        open = false;
        pressed = false;
        dragging = false;
    }

    function take(rect) {
        const x = Math.round(rect.x * k);
        const y = Math.round(rect.y * k);
        const w = Math.min(still.implicitWidth - x, Math.round(rect.width * k));
        const h = Math.min(still.implicitHeight - y, Math.round(rect.height * k));
        open = false;
        pressed = false;
        dragging = false;
        if (w < 2 || h < 2) {
            close();
            return;
        }
        Quickshell.execDetached([Quickshell.shellPath("shot.sh"), frozen, x, y, w, h, then]);
    }

    screen: Desk.screen
    visible: open
    color: "black"
    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "quickshell:screenshot"
    WlrLayershell.keyboardFocus: open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    IpcHandler {
        target: "screenshot"

        function take(): void {
            root.show("copy");
        }

        function edit(): void {
            root.show("edit");
        }

        function html(): void {
            root.show("html");
        }

        function close(): void {
            root.close();
        }
    }

    Connections {
        target: Desk

        function onScreenshotRequested() {
            root.show("copy");
        }
    }

    // the still, and where the pointer is, before anything of ours is on screen
    Process {
        id: freeze
        command: ["sh", "-c", "mkdir -p \"$1\" && grim -o \"$2\" -t ppm \"$1/frozen.ppm\" && hyprctl cursorpos", "freeze", root.dir, root.screen?.name ?? ""]
        stdout: StdioCollector {
            id: where
        }
        onExited: code => {
            if (code !== 0)
                return;
            const m = where.text.match(/(-?\d+),\s*(-?\d+)/);
            if (m)
                root.at = Qt.point(Number(m[1]) - (root.monitor?.x ?? 0), Number(m[2]) - (root.monitor?.y ?? 0));
            still.source = "";
            still.source = "file://" + root.frozen;
            root.open = true;
            keys.forceActiveFocus();
        }
    }

    Image {
        id: still
        anchors.fill: parent
        cache: false
        smooth: false
    }

    // everything but the chosen part sits back
    Item {
        id: shade

        readonly property color tint: Qt.rgba(0, 0, 0, 0.5)
        readonly property real l: root.chosen ? root.chosen.x : 0
        readonly property real t: root.chosen ? root.chosen.y : 0
        readonly property real r: root.chosen ? root.chosen.x + root.chosen.width : 0
        readonly property real b: root.chosen ? root.chosen.y + root.chosen.height : 0

        anchors.fill: parent

        Rectangle { color: shade.tint; width: parent.width; height: root.chosen ? shade.t : parent.height }
        Rectangle { color: shade.tint; y: shade.b; width: parent.width; height: parent.height - shade.b; visible: root.chosen !== null }
        Rectangle { color: shade.tint; y: shade.t; width: shade.l; height: shade.b - shade.t; visible: root.chosen !== null }
        Rectangle { color: shade.tint; x: shade.r; y: shade.t; width: parent.width - shade.r; height: shade.b - shade.t; visible: root.chosen !== null }
    }

    // lines through the pointer, to place a corner exactly
    Rectangle {
        visible: !root.dragging && root.at.x >= 0
        x: root.at.x
        width: 1
        height: parent.height
        color: Theme.text
        opacity: 0.25
    }

    Rectangle {
        visible: !root.dragging && root.at.x >= 0
        y: root.at.y
        width: parent.width
        height: 1
        color: Theme.text
        opacity: 0.25
    }

    Rectangle {
        visible: root.chosen !== null
        x: (root.chosen?.x ?? 0) - 1
        y: (root.chosen?.y ?? 0) - 1
        width: (root.chosen?.width ?? 0) + 2
        height: (root.chosen?.height ?? 0) + 2
        color: "transparent"
        border.color: Theme.border
        border.width: root.dragging ? 1 : 2
    }

    // what is chosen: its size in pixels, and for a window its title
    Box {
        id: tag

        readonly property var c: root.chosen
        visible: c !== null && (c.width > 0 || c.height > 0)
        // under the bottom right corner, or inside it where there is no room
        x: Math.max(8, Math.min(root.width - width - 8, (c?.x ?? 0) + (c?.width ?? 0) - width))
        y: (c?.y ?? 0) + (c?.height ?? 0) + 8 + height > root.height - 70
            ? (c?.y ?? 0) + (c?.height ?? 0) - height - 8
            : (c?.y ?? 0) + (c?.height ?? 0) + 8
        width: tagText.implicitWidth + 24
        height: 30
        radius: Style.pill(height)
        color: Theme.raised
        border.color: Style.outline
        border.width: 1

        Text {
            id: tagText
            anchors.centerIn: parent
            text: Math.round((tag.c?.width ?? 0) * root.k) + " × " + Math.round((tag.c?.height ?? 0) * root.k)
                + (!root.dragging && tag.c?.title ? "   " + (tag.c.title.length > 48 ? tag.c.title.slice(0, 47) + "…" : tag.c.title) : "")
            textFormat: Text.PlainText
            color: Theme.text
            font.family: Theme.font
            font.pixelSize: Theme.fontSize - 3
        }
    }

    Box {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 22
        width: hints.width + 36
        height: 40
        radius: Style.pill(height)
        color: Theme.raised
        border.color: Style.outline
        border.width: 1
        opacity: root.dragging ? 0 : 1
        Behavior on opacity { NumberAnimation { duration: 120 } }

        Row {
            id: hints
            anchors.centerIn: parent
            spacing: 18

            Repeater {
                model: [["drag", "region"], ["click", "window"], ["enter", "screen"], ["tab", "then: " + root.thens[root.then]], ["esc", "cancel"]]

                Row {
                    required property var modelData
                    spacing: 7

                    Text {
                        text: modelData[0]
                        color: Theme.dim
                        font.family: Theme.font
                        font.pixelSize: Theme.fontSize - 3
                    }

                    Text {
                        text: modelData[1]
                        color: Theme.text
                        font.family: Theme.font
                        font.pixelSize: Theme.fontSize - 3
                    }
                }
            }
        }
    }

    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        hoverEnabled: true
        cursorShape: Qt.CrossCursor

        onPressed: mouse => {
            if (mouse.button === Qt.RightButton) {
                root.close();
                return;
            }
            root.at = Qt.point(mouse.x, mouse.y);
            root.from = root.at;
            root.pressed = true;
        }
        onPositionChanged: mouse => {
            root.at = Qt.point(Math.max(0, Math.min(root.width, mouse.x)), Math.max(0, Math.min(root.height, mouse.y)));
            // a few points of travel make a click into a drag
            if (root.pressed && !root.dragging && Math.abs(mouse.x - root.from.x) + Math.abs(mouse.y - root.from.y) > 5)
                root.dragging = true;
        }
        onReleased: mouse => {
            if (mouse.button !== Qt.LeftButton || !root.pressed)
                return;
            root.pressed = false;
            if (root.chosen)
                root.take(root.chosen);
            else
                root.dragging = false;
        }
    }

    Item {
        id: keys

        focus: true
        Keys.onPressed: event => {
            if (event.key === Qt.Key_Escape) {
                root.close();
            } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                root.take({ x: 0, y: 0, width: root.width, height: root.height });
            } else if (event.key === Qt.Key_W) {
                const win = root.windows.find(w => w.focused);
                if (win)
                    root.take(win);
            } else if (event.key === Qt.Key_Tab) {
                const order = Object.keys(root.thens);
                root.then = order[(order.indexOf(root.then) + 1) % order.length];
            } else {
                return;
            }
            event.accepted = true;
        }
    }
}
