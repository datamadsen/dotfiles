import QtQuick
import Quickshell
import Quickshell.Hyprland

// Native Hyprland workspaces (no script): the ones that exist, each with
// the icon of the app on it (see bar.jsonc). A marker slides between workspaces (a
// line under the active one, or a pill behind it in a round style), and
// hovering an icon opens a live peek at that workspace.
Item {
    id: root

    required property var screen
    property var peek: null   // the Peek popup

    readonly property var conf: BarConfig.cfg["hyprland/workspaces"] ?? {}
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
    // the workspace the peek is showing, when that is another than the one on screen
    readonly property int peekId: peek?.shown ? peek.wsId : -1
    readonly property Item peekItem: buttons.count && peekId !== activeId ? button(peekId) : null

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
                required property int index
                readonly property var ws: Hyprland.workspaces.values.find(w => w.id === modelData) ?? null

                width: icon.implicitWidth + 12
                height: row.height

                Text {
                    id: icon
                    anchors.centerIn: parent
                    text: Desk.workspaceIcon(button.modelData) || button.modelData
                    color: Theme.text
                    opacity: button.ws || button.modelData === root.activeId || button.modelData === root.peekId || area.containsMouse ? 1 : 0.45
                    font.family: Theme.font
                    font.pixelSize: Math.round(Theme.fontSize * Desk.workspaceIconScale(button.modelData))
                    Behavior on opacity { NumberAnimation { duration: 150 } }
                }

                // the number Alt goes here with, while Alt is held: the place
                // in the bar, the tenth being 0
                Text {
                    visible: opacity > 0
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    anchors.rightMargin: 1
                    anchors.bottomMargin: Style.soft ? 3 : 6
                    text: (button.index + 1) % 10
                    color: Theme.border
                    opacity: Desk.numbersShown && button.index < 10 ? 1 : 0
                    font.family: Theme.font
                    font.pixelSize: Math.round(Theme.fontSize * 0.62)
                    font.bold: true
                    Behavior on opacity { NumberAnimation { duration: 120 } }
                }

                Box {
                    visible: button.ws?.urgent ?? false
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: Style.soft ? 2 : 5
                    width: Style.soft ? 4 : parent.width
                    height: Style.soft ? 4 : 2
                    radius: Style.pill(height)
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

    Box {
        visible: root.activeItem !== null
        z: -1
        x: root.activeItem?.x ?? 0
        width: root.activeItem?.width ?? 0
        y: Style.soft ? (parent.height - height) / 2 : parent.height - 5 - height
        height: Style.soft ? 24 : 2
        radius: Style.pill(height)
        color: Style.soft ? Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.16) : Theme.text
        Behavior on x { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
        Behavior on width { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
    }

    // Where the peek is: a second marker in the accent colour, which sets out
    // from the workspace on screen and follows the peek along the icons (with
    // Super-Tab, or the pointer), so it is plain how far from home one is.
    Box {
        readonly property Item at: root.peekItem ?? root.activeItem

        visible: opacity > 0
        z: -1
        x: at?.x ?? 0
        width: at?.width ?? 0
        y: Style.soft ? (parent.height - height) / 2 : parent.height - 5 - height
        height: Style.soft ? 24 : 2
        radius: Style.pill(height)
        color: Style.soft ? "transparent" : Theme.border
        border.color: Theme.border
        border.width: Style.soft ? 2 : 0
        opacity: root.peekItem ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 150 } }
        Behavior on x { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
        Behavior on width { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
    }
}
