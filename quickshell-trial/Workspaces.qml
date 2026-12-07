import QtQuick
import Quickshell
import Quickshell.Hyprland

// Native Hyprland workspaces (no script), using the icons and persistent
// workspaces from the waybar config. The underline slides between workspaces,
// and hovering an icon opens a live peek at that workspace.
Item {
    id: root

    required property var screen
    property var peek: null   // the Peek popup

    readonly property var conf: Waybar.cfg["hyprland/workspaces"] ?? {}
    readonly property var icons: conf["format-icons"] ?? {}
    readonly property var monitor: Hyprland.monitorFor(screen)
    readonly property int activeId: monitor?.activeWorkspace?.id ?? -1
    readonly property var ids: {
        const set = new Set(Object.keys(conf["persistent-workspaces"] ?? {}).map(Number));
        for (const ws of Hyprland.workspaces.values) {
            if (ws.id > 0 && (!ws.monitor || ws.monitor === monitor))
                set.add(ws.id);
        }
        return [...set].sort((a, b) => a - b);
    }
    readonly property Item activeItem: buttons.count ? button(activeId) : null

    function button(id) {
        const i = ids.indexOf(id);
        return i >= 0 && i < buttons.count ? buttons.itemAt(i) : null;
    }

    implicitWidth: row.implicitWidth

    Row {
        id: row
        height: parent.height
        spacing: 3

        Repeater {
            id: buttons
            model: root.ids

            Item {
                id: button
                required property int modelData
                readonly property var ws: Hyprland.workspaces.values.find(w => w.id === modelData) ?? null

                width: icon.implicitWidth + 12
                height: row.height

                Text {
                    id: icon
                    anchors.centerIn: parent
                    text: root.icons[button.modelData] ?? root.icons.default ?? button.modelData
                    color: Theme.text
                    opacity: button.ws || button.modelData === root.activeId || area.containsMouse ? 1 : 0.45
                    font.family: Theme.font
                    font.pixelSize: Theme.fontSize
                    Behavior on opacity { NumberAnimation { duration: 150 } }
                }

                Rectangle {
                    visible: button.ws?.urgent ?? false
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: 5
                    width: parent.width
                    height: 2
                    color: Theme.border
                }

                MouseArea {
                    id: area
                    anchors.fill: parent
                    hoverEnabled: true
                    onEntered: root.peek?.request(button.modelData)
                    onExited: root.peek?.release()
                    onClicked: {
                        Desk.goWorkspace(button.modelData);
                        root.peek?.close();
                    }
                }
            }
        }
    }

    Rectangle {
        visible: root.activeItem !== null
        x: root.activeItem?.x ?? 0
        width: root.activeItem?.width ?? 0
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 5
        height: 2
        color: Theme.text
        Behavior on x { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
        Behavior on width { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
    }
}
