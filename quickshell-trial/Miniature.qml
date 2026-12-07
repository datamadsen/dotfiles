import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland

// A live, scaled-down picture of one workspace: wallpaper, the bar, and every
// window where it really sits. Give it a width and a height in the screen's
// proportions.
Item {
    id: root

    required property int wsId
    required property var screen     // the ShellScreen the workspace is shown on
    property real barHeight: 36
    property real radius: 0          // rounded corners, for a miniature that stands alone
    property bool live: true
    property var hoveredWindow: null

    signal windowClicked(var win)
    signal backgroundClicked()

    readonly property real k: width / screen.width
    readonly property var monitor: Hyprland.monitorFor(screen)
    readonly property var ws: Hyprland.workspaces.values.find(w => w.id === wsId) ?? null
    readonly property bool empty: !ws || ws.toplevels.values.length === 0

    Clip {
        anchors.fill: parent
        radius: root.radius

        Rectangle {
            anchors.fill: parent
            color: Qt.darker(Theme.base, 1.3)
        }

        Image {
            anchors.fill: parent
            source: Theme.wallpaper ? "file://" + Theme.wallpaper : ""
            sourceSize.width: 1536
            sourceSize.height: 960
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
        }

        // the bar itself, when it is a strip (a floating one is too slight to draw)
        Rectangle {
            visible: !Style.floatingBar
            width: parent.width
            height: root.barHeight * root.k
            color: Theme.base
        }

        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: root.backgroundClicked()
        }

        Repeater {
            model: root.ws ? root.ws.toplevels : null

            Item {
                id: thumb

                required property var modelData   // a HyprlandToplevel
                readonly property var ipc: modelData.lastIpcObject
                readonly property bool placed: ipc.at !== undefined && ipc.size !== undefined

                visible: placed
                x: placed ? (ipc.at[0] - (root.monitor?.x ?? 0)) * root.k : 0
                y: placed ? (ipc.at[1] - (root.monitor?.y ?? 0)) * root.k : 0
                width: placed ? ipc.size[0] * root.k : 0
                height: placed ? ipc.size[1] * root.k : 0
                // fullscreen over floating over tiled, most recently focused on top
                z: 10 + (ipc.fullscreen ? 2 : ipc.floating ? 1 : 0) - (ipc.focusHistoryID ?? 0) / 1000

                Rectangle {
                    anchors.fill: parent
                    color: Theme.base
                }

                ScreencopyView {
                    anchors.fill: parent
                    captureSource: thumb.modelData.wayland
                    live: root.live
                    // shrink through a full-size mipmapped layer so small text stays smooth
                    layer.enabled: hasContent
                    layer.textureSize: sourceSize
                    layer.mipmap: true
                    layer.smooth: true
                }

                Rectangle {
                    anchors.fill: parent
                    color: "transparent"
                    border.color: Theme.border
                    border.width: 2
                    opacity: root.hoveredWindow === thumb.modelData ? 1 : 0
                    Behavior on opacity { NumberAnimation { duration: 120 } }
                }

                MouseArea {
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onEntered: root.hoveredWindow = thumb.modelData
                    onExited: {
                        if (root.hoveredWindow === thumb.modelData)
                            root.hoveredWindow = null;
                    }
                    onClicked: root.windowClicked(thumb.modelData)
                }
            }
        }

        Rectangle {
            visible: root.empty
            anchors.centerIn: parent
            z: 20
            width: emptyLabel.implicitWidth + 24
            height: emptyLabel.implicitHeight + 12
            radius: Style.radiusSmall
            color: Theme.base
            opacity: 0.85

            Text {
                id: emptyLabel
                anchors.centerIn: parent
                text: "empty"
                color: Theme.dim
                font.family: Theme.font
                font.pixelSize: Theme.fontSize - 2
            }
        }
    }
}
