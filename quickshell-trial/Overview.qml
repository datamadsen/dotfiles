import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland

// Workspace overview: every workspace as a live miniature. Click a workspace
// or a window to go there; arrows + Enter, a digit, or Escape work too.
// Opened by a three-finger swipe up (see the trial block in hyprland.lua).
PanelWindow {
    id: root

    property bool open: false
    property int selected: -1   // workspace id under the pointer / keyboard cursor

    readonly property var ids: Desk.workspaceIds
    readonly property int count: ids.length
    readonly property int cols: count <= 3 ? Math.max(1, count) : count === 4 ? 2 : count <= 6 ? 3 : 4
    readonly property int rows: Math.ceil(count / cols)
    readonly property int gap: 40
    readonly property int labelHeight: 42
    readonly property real screenWidth: screen?.width ?? 1920
    readonly property real screenHeight: screen?.height ?? 1200
    readonly property real ratio: screenHeight / screenWidth
    readonly property int cellWidth: Math.floor(Math.min(
        (screenWidth - 240 - (cols - 1) * gap) / cols,
        ((screenHeight - 200 - (rows - 1) * gap) / rows - labelHeight) / ratio))
    readonly property int cellHeight: Math.round(cellWidth * ratio)

    function show() {
        selected = Hyprland.focusedWorkspace?.id ?? ids[0] ?? -1;
        Hyprland.refreshToplevels();
        open = true;
    }

    function close() {
        open = false;
    }

    // Hyprland hands focus back to the old window when this panel (which holds
    // the keyboard) goes away, so switching has to wait until it is gone.
    property var pending: null

    function leaveThen(action) {
        pending = action;
        close();
    }

    function go(id) {
        leaveThen(() => Desk.goWorkspace(id));
    }

    onVisibleChanged: {
        if (!visible && pending)
            afterUnmap.restart();
    }

    Timer {
        id: afterUnmap
        interval: 30
        onTriggered: {
            const action = root.pending;
            root.pending = null;
            if (action)
                action();
        }
    }

    function move(delta) {
        const i = ids.indexOf(selected) + delta;
        if (i >= 0 && i < count)
            selected = ids[i];
    }

    screen: Desk.screen
    visible: open || (backdrop.opacity > 0 && !pending)   // no fade-out when a switch is waiting
    color: "transparent"
    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "quickshell:overview"
    WlrLayershell.keyboardFocus: open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    IpcHandler {
        target: "overview"

        function open(): void {
            root.show();
        }

        function close(): void {
            root.close();
        }

        function go(ws: int): void {
            root.go(ws);
        }

        function toggle(): void {
            root.open ? root.close() : root.show();
        }
    }

    // Hyprland only reports window geometry when asked
    Timer {
        interval: 500
        repeat: true
        running: root.visible
        onTriggered: Hyprland.refreshToplevels()
    }

    Rectangle {
        id: backdrop

        anchors.fill: parent
        color: Qt.darker(Theme.base, 1.25)
        opacity: root.open ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }

        // the wallpaper, pushed well back
        Image {
            anchors.fill: parent
            source: Theme.wallpaper ? "file://" + Theme.wallpaper : ""
            sourceSize.width: 1536
            sourceSize.height: 960
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            opacity: 0.25
        }

        MouseArea {
            anchors.fill: parent
            onClicked: root.close()
        }
    }

    Item {
        id: grid

        anchors.centerIn: parent
        width: root.cols * root.cellWidth + (root.cols - 1) * root.gap
        height: root.rows * (root.cellHeight + root.labelHeight) + (root.rows - 1) * root.gap
        opacity: root.open ? 1 : 0
        scale: root.open ? 1 : 0.96
        Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
        Behavior on scale { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }

        focus: true
        Keys.onPressed: event => {
            if (event.key === Qt.Key_Escape)
                root.close();
            else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space)
                root.go(root.selected);
            else if (event.key === Qt.Key_Right || event.key === Qt.Key_Tab)
                root.move(1);
            else if (event.key === Qt.Key_Left || event.key === Qt.Key_Backtab)
                root.move(-1);
            else if (event.key === Qt.Key_Down)
                root.move(root.cols);
            else if (event.key === Qt.Key_Up)
                root.move(-root.cols);
            else if (event.key >= Qt.Key_1 && event.key <= Qt.Key_9 && root.ids.includes(event.key - Qt.Key_0))
                root.go(event.key - Qt.Key_0);
        }

        Repeater {
            model: root.visible ? root.ids : []

            Item {
                id: cell

                required property int modelData   // workspace id
                required property int index
                readonly property int row: Math.floor(index / root.cols)
                readonly property int inRow: row === root.rows - 1 ? root.count - row * root.cols : root.cols
                readonly property bool current: modelData === root.selected
                readonly property bool active: modelData === Hyprland.focusedWorkspace?.id

                // a short last row is centred under the full ones
                x: (grid.width - (inRow * root.cellWidth + (inRow - 1) * root.gap)) / 2 + (index % root.cols) * (root.cellWidth + root.gap)
                y: row * (root.cellHeight + root.labelHeight + root.gap)
                width: root.cellWidth
                height: root.cellHeight + root.labelHeight
                scale: current ? 1.03 : 1
                Behavior on scale { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }

                HoverHandler {
                    onHoveredChanged: {
                        if (hovered)
                            root.selected = cell.modelData;
                    }
                }

                // each workspace is a card over the backdrop; the selected one comes forward
                Shadow {
                    anchors.fill: mini
                    depth: cell.current ? 3 : 1.4
                    radius: mini.radius
                }

                Miniature {
                    id: mini

                    wsId: cell.modelData
                    screen: root.screen
                    radius: Style.radiusMid
                    width: root.cellWidth
                    height: root.cellHeight
                    live: root.visible
                    onWindowClicked: win => root.leaveThen(() => Desk.focusWindow(win))
                    onBackgroundClicked: root.go(cell.modelData)
                }

                Rectangle {
                    anchors.fill: mini
                    anchors.margins: -4
                    radius: Style.soft ? mini.radius + 4 : 0
                    color: "transparent"
                    border.color: cell.current ? Theme.border : Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.18)
                    border.width: cell.current ? 2 : 1
                    Behavior on border.color { ColorAnimation { duration: 140 } }
                }

                Text {
                    id: label

                    anchors.top: mini.bottom
                    anchors.topMargin: 14
                    text: Desk.workspaceIcon(cell.modelData) + "  " + Desk.workspaceName(cell.modelData)
                    textFormat: Text.PlainText
                    color: cell.current || cell.active ? Theme.text : Theme.dim
                    font.family: Theme.font
                    font.pixelSize: Theme.fontSize
                }

                // same underline the bar puts under the active workspace
                Rectangle {
                    visible: cell.active
                    anchors.top: label.bottom
                    anchors.topMargin: 3
                    anchors.left: label.left
                    width: label.width
                    height: 2
                    color: Theme.text
                }

                Text {
                    anchors.verticalCenter: label.verticalCenter
                    anchors.right: parent.right
                    width: Math.min(implicitWidth, parent.width - label.width - 24)
                    text: {
                        const wins = mini.ws?.toplevels.values ?? [];
                        return mini.hoveredWindow ? mini.hoveredWindow.title : wins.length === 0 ? "" : wins.length === 1 ? wins[0].title : wins.length + " windows";
                    }
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    color: Theme.dim
                    font.family: Theme.font
                    font.pixelSize: Theme.fontSize - 2
                }
            }
        }
    }
}
