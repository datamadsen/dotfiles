import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland

// Super-Tab: the workspaces laid out in the order they were last used, the
// one on screen first, so that each Tab moves the frame one place to the
// right. Those with windows are live miniatures; the empty ones follow as
// narrow tiles with only their icon. Hyprland binds drive it (see the
// Super-Tab block in hyprland.lua): Tab steps on, Shift+Tab back, letting go
// of Super goes to the workspace framed, Escape stays put.
PanelWindow {
    id: root

    property bool open: false
    property bool shown: false   // lags open slightly, so a quick tap switches without flashing the panel
    property var list: []        // workspace ids, settled at the first Tab
    property int index: 0

    readonly property int gap: 16
    readonly property int pad: 20
    readonly property int labelHeight: 30
    readonly property int slimWidth: 64
    readonly property var monitor: Hyprland.monitorFor(screen)
    readonly property real maxWidth: (screen?.width ?? 1920) - 200
    readonly property real shape: screen ? screen.height / screen.width : 0.625
    readonly property int full: list.filter(id => occupied(id)).length
    // shrink the miniatures when there are too many workspaces to fit at full size
    readonly property int cardWidth: Math.round(Math.max(110, Math.min(320,
        (maxWidth - 2 * pad - gap * (list.length - 1) - slimWidth * (list.length - full)) / Math.max(1, full))))
    readonly property int cardHeight: Math.round(cardWidth * shape)

    function occupied(id) {
        const ws = Hyprland.workspaces.values.find(w => w.id === id);
        return (ws?.toplevels.values.length ?? 0) > 0;
    }

    // The workspace on screen, then the others with windows by how recently
    // one of their windows had the focus, then the empty ones as in the bar.
    function settle() {
        const here = monitor?.activeWorkspace?.id ?? -1;
        const set = new Set(Object.keys(Desk.conf["persistent-workspaces"] ?? {}).map(Number));
        for (const ws of Hyprland.workspaces.values) {
            if (ws.id > 0 && (!ws.monitor || ws.monitor === monitor))
                set.add(ws.id);
        }
        const ids = [...set].sort((a, b) => a - b);
        const recent = Desk.windows.map(t => t.workspace?.id ?? -1);
        return [...new Set([here].concat(recent, ids))].filter(id => ids.includes(id));
    }

    function step(delta) {
        if (!open) {
            list = settle();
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
        const id = list[index];
        close();
        Desk.goWorkspace(id);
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
    WlrLayershell.namespace: "quickshell:workspaces"
    // no keyboard focus, as for Alt-Tab (see Switcher)
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    Timer {
        id: showDelay
        interval: 90
        onTriggered: root.shown = root.open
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

                    required property int modelData   // a workspace id
                    required property int index
                    readonly property bool current: index === root.index
                    readonly property bool occupied: root.occupied(modelData)

                    Item {
                        width: card.occupied ? root.cardWidth : root.slimWidth
                        height: root.cardHeight

                        // the selected workspace comes forward
                        Shadow {
                            depth: card.current ? 1.6 : 0.5
                            radius: Style.radiusSmall
                        }

                        Loader {
                            anchors.fill: parent
                            active: card.occupied

                            sourceComponent: Miniature {
                                wsId: card.modelData
                                screen: root.screen
                                radius: Style.radiusSmall
                                live: root.visible
                                onWindowClicked: win => {
                                    root.close();
                                    Desk.focusWindow(win);
                                }
                                onBackgroundClicked: {
                                    root.index = card.index;
                                    root.commit();
                                }
                            }
                        }

                        // an empty workspace: only what stands for it
                        Box {
                            anchors.fill: parent
                            visible: !card.occupied
                            radius: Style.radiusSmall
                            color: Qt.darker(Theme.base, 1.3)

                            Text {
                                anchors.centerIn: parent
                                text: Desk.workspaceIcon(card.modelData) || card.modelData
                                textFormat: Text.PlainText
                                color: Theme.text
                                opacity: card.current ? 1 : 0.6
                                font.family: Theme.font
                                font.pixelSize: Math.round((Theme.fontSize + 6) * Desk.workspaceIconScale(card.modelData))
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

                        // the workspaces not selected sit back a little
                        Box {
                            anchors.fill: parent
                            visible: card.occupied
                            radius: Style.radiusSmall
                            color: Theme.raised
                            opacity: card.current ? 0 : 0.3
                            Behavior on opacity { NumberAnimation { duration: 100 } }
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
                    }

                    Text {
                        width: parent.width
                        height: root.labelHeight
                        verticalAlignment: Text.AlignBottom
                        horizontalAlignment: card.occupied ? Text.AlignLeft : Text.AlignHCenter
                        text: card.occupied
                            ? Desk.workspaceIcon(card.modelData) + "  " + Desk.workspaceName(card.modelData)
                            : card.index === 0 ? "here" : ""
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
