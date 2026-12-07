import QtQuick
import Quickshell
import Quickshell.Hyprland

// A panel that hangs under one of the bar's modules. It opens on hover like a
// tooltip, stays while the pointer is inside it, and a click on the module
// pins it open until the next click on the module or anywhere else.
// Children go into a column inside the panel.
PopupWindow {
    id: root

    required property var bar
    property Item target: null      // the module it belongs to
    property bool shown: false
    property bool inside: false     // pointer is over the panel
    property bool pinned: false
    property int panelWidth: 400
    property int pad: 18
    default property alias content: holder.data

    signal opening()                // about to appear: a moment to reset state

    // the interface the modules use, shared with the tooltip
    function show(item) {
        target = item;
        leave.stop();
        if (!shown) {
            opening();
            delay.restart();
        }
    }

    function hide(item) {
        delay.stop();
        leave.restart();
    }

    function click(item) {
        if (pinned) {
            close();
            return true;
        }
        target = item;
        delay.stop();
        leave.stop();
        if (!shown)
            opening();
        pinned = true;
        shown = true;
        return true;
    }

    // from a key bind: open pinned, without a hover
    function toggle() {
        if (shown) {
            close();
            return;
        }
        target = null;   // not opened from a module: sit at the bar's right end
        opening();
        pinned = true;
        shown = true;
    }

    function close() {
        delay.stop();
        pinned = false;
        shown = false;
    }

    // Room around the panel for its shadow; the mask keeps that margin from
    // catching the pointer. Above, the window stops at the bar's edge: one that
    // opens over the bar takes the pointer from the module for a moment.
    readonly property int room: shadow.reach
    anchor.window: bar
    // under its module, or at the bar's right end when opened without one
    anchor.rect.x: (target ? Math.min(bar.width - box.width - Style.edge, Math.max(Style.edge, target.mapToItem(null, target.width / 2, 0).x - box.width / 2)) : bar.width - box.width - Style.edge) - room
    anchor.rect.y: bar.height
    anchor.adjustment: PopupAdjustment.None
    implicitWidth: box.width + 2 * room
    implicitHeight: box.height + Style.lift + room
    mask: Region { item: box }
    color: "transparent"
    visible: shown || box.opacity > 0

    HyprlandFocusGrab {
        windows: [root, root.bar]
        active: root.pinned
        onCleared: root.close()
    }

    Timer {
        id: delay
        interval: 250
        onTriggered: root.shown = true
    }

    // time to cross the gap between the module and the panel
    Timer {
        id: leave
        interval: 250
        onTriggered: {
            if (!root.inside && !root.pinned)
                root.shown = false;
        }
    }

    Rectangle {
        id: box

        x: root.room
        y: Style.lift
        width: root.panelWidth
        height: holder.height + 2 * root.pad
        radius: Style.radius
        color: Style.surface
        border.color: Style.outline
        border.width: 1
        opacity: root.shown ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
        transform: Translate {
            y: root.shown ? 0 : -8
            Behavior on y { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
        }

        Shadow {
            id: shadow
            depth: 2
        }

        HoverHandler {
            onHoveredChanged: {
                root.inside = hovered;
                if (hovered)
                    leave.stop();
                else
                    leave.restart();
            }
        }

        Column {
            id: holder

            x: root.pad
            y: root.pad
            width: parent.width - 2 * root.pad
            spacing: 16
        }
    }
}
