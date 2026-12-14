import QtQuick
import Quickshell
import Quickshell.Hyprland

// Hover a workspace in the bar to peek at it: a live miniature of that
// workspace, every window still updating. Moving along the icons slides from
// one workspace to the next; clicking a window jumps straight to it.
PopupWindow {
    id: root

    required property var bar
    required property var switcher   // the Workspaces item this hangs under

    property int wsId: -1
    property bool armed: false       // the pointer is on a workspace icon or on the popup
    property bool shown: false
    property bool keyed: false       // being stepped through from the keyboard
    property var hoveredWindow: null

    readonly property real k: 0.4    // miniature size relative to the screen
    readonly property int gap: 16
    readonly property int pad: 8
    readonly property int miniWidth: Math.round(bar.screen.width * k)
    readonly property int miniHeight: Math.round(bar.screen.height * k)
    readonly property var ids: switcher.ids
    readonly property int index: Math.max(0, ids.indexOf(wsId))
    readonly property Item mark: ids.length ? switcher.button(wsId) : null
    readonly property var workspace: Hyprland.workspaces.values.find(w => w.id === wsId) ?? null
    // miniatures only exist (and only capture) while the peek is in use
    readonly property bool loaded: armed || visible

    readonly property string summary: {
        if (hoveredWindow)
            return hoveredWindow.title;
        const wins = workspace?.toplevels.values ?? [];
        return wins.length === 0 ? "empty" : wins.length === 1 ? wins[0].title : wins.length + " windows";
    }

    // Pointer arrived on a workspace icon.
    function request(id) {
        wsId = id;
        armed = true;
        hideDelay.stop();
        Hyprland.refreshToplevels();
        if (!shown)
            showDelay.restart();
    }

    // Pointer left the icons or the popup.
    function release() {
        if (keyed)
            return;
        showDelay.stop();
        hideDelay.restart();
    }

    // Open on a workspace right away and stay open (used over IPC).
    function pin(id) {
        request(id);
        showDelay.stop();
        shown = true;
    }

    // From the keyboard (Super-Tab): on to the workspace used before this
    // one, then the one before that, and so on to those not used at all (in
    // the order of the bar); back again with -1. A single Tab so goes to and
    // fro between two workspaces. The order is settled at the first Tab. The
    // peek stays open until the key is let go (commit) or Escape is pressed
    // (close).
    property var order: []

    function step(by) {
        if (!ids.length)
            return;
        if (!keyed) {
            const recent = Desk.windows.map(t => t.workspace?.id ?? -1);
            order = [...new Set([switcher.activeId].concat(recent, ids))].filter(id => ids.includes(id));
        }
        const n = order.length;
        const i = order.indexOf(keyed ? wsId : switcher.activeId);
        keyed = true;
        pin(order[(((i < 0 ? 0 : i + by) % n) + n) % n]);
    }

    function commit() {
        if (!keyed)
            return;
        Desk.goWorkspace(wsId);
        close();
    }

    function close() {
        showDelay.stop();
        hideDelay.stop();
        shown = false;
        armed = false;
        keyed = false;
    }

    anchor.window: bar
    // Room around the panel for its shadow (see CalendarPopup for why not above);
    // on the left only as far as the screen edge, where the popup's corner must stay.
    readonly property int room: shadow.reach
    // under the workspace icons, or in line with the island they sit on
    readonly property int left: Style.floatingBar ? bar.inset : switcher.x
    readonly property int roomLeft: Math.min(room, Math.max(0, left))
    anchor.rect.x: left - roomLeft
    anchor.rect.y: bar.height
    implicitWidth: box.width + roomLeft + room
    implicitHeight: box.height + Style.lift + room
    mask: Region { item: box }
    color: "transparent"
    visible: shown || box.opacity > 0

    Timer {
        id: showDelay
        interval: 250
        onTriggered: root.shown = true
    }

    Timer {
        id: hideDelay
        interval: 250
        onTriggered: root.close()
    }

    // Hyprland only reports window geometry when asked
    Timer {
        interval: 500
        repeat: true
        running: root.visible
        onTriggered: Hyprland.refreshToplevels()
    }

    Box {
        id: box

        x: root.roomLeft
        y: Style.lift
        width: root.miniWidth + 2 * root.pad
        height: root.pad + root.miniHeight + caption.height
        radius: Style.radius
        color: Style.surface
        border.color: Style.outline
        border.width: 1
        opacity: root.shown ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
        transform: Translate {
            y: root.shown ? 0 : -10
            Behavior on y { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
        }

        HoverHandler {
            onHoveredChanged: hovered ? hideDelay.stop() : root.release()
        }

        Shadow {
            id: shadow
            depth: 2
        }

        // ties the popup to the icon being peeked (a square popup only: the
        // line would cut across a round corner)
        Rectangle {
            visible: !Style.soft
            x: Math.min(root.mark?.x ?? 0, box.width - width)
            width: root.mark?.width ?? 0
            height: 2
            color: Theme.text
            Behavior on x { enabled: root.shown; NumberAnimation { duration: 320; easing.type: Easing.OutCubic } }
        }

        Clip {
            x: root.pad
            y: root.pad
            width: root.miniWidth
            height: root.miniHeight
            radius: Style.radiusMid

            // all workspaces side by side; the popup is a window onto one of them
            Row {
                x: -root.index * (root.miniWidth + root.gap)
                spacing: root.gap
                Behavior on x { enabled: root.shown; NumberAnimation { duration: 320; easing.type: Easing.OutCubic } }

                Repeater {
                    model: root.loaded ? root.ids : []

                    Miniature {
                        required property int modelData

                        wsId: modelData
                        screen: root.bar.screen
                        barHeight: root.bar.height
                        width: root.miniWidth
                        height: root.miniHeight
                        live: root.visible
                        onHoveredWindowChanged: root.hoveredWindow = hoveredWindow
                        onWindowClicked: win => {
                            Desk.focusWindow(win);
                            root.close();
                        }
                        onBackgroundClicked: {
                            Desk.goWorkspace(wsId);
                            root.close();
                        }
                    }
                }
            }
        }

        // outline that sets the miniature screen apart from the popup around it
        Box {
            x: root.pad - 1
            y: root.pad - 1
            width: root.miniWidth + 2
            height: root.miniHeight + 2
            radius: Style.soft ? Style.radiusMid + 1 : 0
            color: "transparent"
            border.color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.18)
            border.width: 1
        }

        Item {
            id: caption

            x: root.pad + 4
            y: root.pad + root.miniHeight
            width: root.miniWidth - 8
            height: 34

            Text {
                id: nameLabel
                anchors.verticalCenter: parent.verticalCenter
                text: Desk.workspaceIcon(root.wsId) + "  " + Desk.workspaceName(root.wsId)
                textFormat: Text.PlainText
                color: Theme.text
                font.family: Theme.font
                font.pixelSize: Theme.fontSize - 2
            }

            Text {
                anchors.verticalCenter: parent.verticalCenter
                anchors.right: parent.right
                width: Math.min(implicitWidth, parent.width - nameLabel.width - 24)
                text: root.summary
                textFormat: Text.PlainText
                elide: Text.ElideRight
                color: Theme.dim
                font.family: Theme.font
                font.pixelSize: Theme.fontSize - 2
            }
        }
    }
}
