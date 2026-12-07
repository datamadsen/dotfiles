import QtQuick
import Quickshell
import Quickshell.Hyprland

// Under the window title: how the windows of this workspace are arranged.
// Each choice is drawn the way it would lay out the windows that are here now.
BarPopup {
    id: root

    readonly property var monitor: Hyprland.monitorFor(bar.screen)
    readonly property var ws: monitor?.activeWorkspace ?? null
    readonly property int wsId: ws?.id ?? 0
    readonly property int count: (ws?.toplevels.values ?? []).filter(t => !t.lastIpcObject.floating).length
    readonly property string current: Layouts.of(wsId)
    // small things to do in the arrangement in use: label, message to the layout
    readonly property var extras: ({
        tiles: [["Flip split", "togglesplit"], ["Swap sides", "swapsplit"]],
        main: [["Make this the main window", "swapwithmaster"]],
        top: [["Make this the main window", "swapwithmaster"]],
        centre: [["Make this the main window", "swapwithmaster"]],
        columns: [["Narrower", "colresize -conf"], ["Wider", "colresize +conf"]],
        single: [["Previous", "cycleprev"], ["Next", "cyclenext"]]
    })

    // The keys that move windows about, so they need not be remembered: first
    // those of the arrangement in use, then those that work in all of them.
    // Written out by hand from the binds in hypr/hyprland.lua, as Hyprland
    // does not say what a bind in Lua does. Keep the two in step.
    readonly property var keys: ({
        tiles: [["Super J", "Flip split"], ["Super Shift J", "Swap sides"], ["Super P", "Keep the window's own size"]]
    })
    readonly property var commonKeys: [
        ["Super (Shift) R", "Swap with the next (previous)"],
        ["Super Shift \u2190\u2191\u2193\u2192", "Swap with the neighbour there"],
        ["Alt \u2212 / =", "Narrower / wider"],
        ["Alt Shift \u2212 / =", "Shorter / taller"],
        ["Super F", "Fullscreen"],
        ["Super drag", "Move; right button resizes"]
    ]

    // where a layout puts n windows, as parts of a unit square: [x, y, w, h]
    function boxes(key, n) {
        const out = [];
        if (key === "tiles") {
            let x = 0, y = 0, w = 1, h = 1;
            for (let i = 0; i < n; i++) {
                if (i === n - 1) {
                    out.push([x, y, w, h]);
                } else if (w * 1.6 >= h) {
                    out.push([x, y, w / 2, h]);
                    x += w / 2;
                    w /= 2;
                } else {
                    out.push([x, y, w, h / 2]);
                    y += h / 2;
                    h /= 2;
                }
            }
        } else if (key === "main" || (key === "centre" && n < 3)) {
            out.push([0, 0, n > 1 ? 0.56 : 1, 1]);
            for (let i = 1; i < n; i++)
                out.push([0.56, (i - 1) / (n - 1), 0.44, 1 / (n - 1)]);
        } else if (key === "top") {
            out.push([0, 0, 1, n > 1 ? 0.56 : 1]);
            for (let i = 1; i < n; i++)
                out.push([(i - 1) / (n - 1), 0.56, 1 / (n - 1), 0.44]);
        } else if (key === "centre") {
            out.push([0.26, 0, 0.48, 1]);
            const right = Math.ceil((n - 1) / 2), left = n - 1 - right;
            for (let i = 0; i < right; i++)
                out.push([0.74, i / right, 0.26, 1 / right]);
            for (let i = 0; i < left; i++)
                out.push([0, i / left, 0.26, 1 / left]);
        } else if (key === "columns") {
            // the last one runs off the edge
            for (let i = 0; i < n; i++)
                out.push([i * 0.42, 0, 0.42, 1]);
        } else {
            // one at a time: the others wait behind
            for (let i = n - 1; i >= 0; i--)
                out.push([i * 0.05, 0, 1 - (n - 1) * 0.05, 1 - i * 0.07]);
        }
        return out;
    }

    panelWidth: 440

    Item {
        width: parent.width
        height: 40

        Column {
            anchors.verticalCenter: parent.verticalCenter
            spacing: 2

            Text {
                text: "Arrange " + Desk.workspaceName(root.wsId).toLowerCase()
                textFormat: Text.PlainText
                color: Theme.text
                font.family: Theme.font
                font.pixelSize: Theme.fontSize + 2
            }

            Text {
                text: root.count === 1 ? "1 window" : root.count + " windows · click again to rotate them"
                color: Theme.dim
                font.family: Theme.font
                font.pixelSize: Theme.fontSize - 3
            }
        }
    }

    Grid {
        id: grid

        width: parent.width
        columns: 3
        spacing: 8

        Repeater {
            model: Layouts.options

            Box {
                id: tile

                required property var modelData
                readonly property bool on: modelData.key === root.current
                // drawn with the windows that are here, or a few for show
                readonly property var parts: root.boxes(modelData.key, Math.max(2, Math.min(4, root.count < 2 ? 3 : root.count)))

                width: (grid.width - 16) / 3
                height: 112
                radius: Style.radiusMid
                color: on ? Qt.rgba(Theme.border.r, Theme.border.g, Theme.border.b, 0.6)
                          : Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, area.containsMouse ? 0.12 : 0.06)
                Behavior on color { ColorAnimation { duration: 120 } }

                Item {
                    id: picture

                    x: 14
                    y: 12
                    width: parent.width - 28
                    height: 62
                    clip: true

                    Repeater {
                        model: tile.parts

                        Box {
                            required property var modelData
                            required property int index

                            x: modelData[0] * picture.width + 1.5
                            y: modelData[1] * picture.height + 1.5
                            width: modelData[2] * picture.width - 3
                            height: modelData[3] * picture.height - 3
                            radius: Style.soft ? 3 : 0
                            color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, tile.modelData.key === "single" ? 1 : index === 0 ? 0.85 : 0.45)
                            border.color: tile.on ? Qt.rgba(Theme.border.r, Theme.border.g, Theme.border.b, 1) : Theme.raised
                            border.width: tile.modelData.key === "single" ? 1 : 0
                            opacity: tile.modelData.key === "single" && index < tile.parts.length - 1 ? 0.45 : 1
                        }
                    }
                }

                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: 10
                    text: tile.modelData.name
                    color: Theme.text
                    opacity: tile.on ? 1 : 0.8
                    font.family: Theme.font
                    font.pixelSize: Theme.fontSize - 3
                }

                MouseArea {
                    id: area
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    // the one in use, clicked again, moves the windows round in it
                    onClicked: tile.on ? Layouts.cycle(root.wsId) : Layouts.apply(root.wsId, tile.modelData.key)
                }
            }
        }
    }

    Item {
        width: parent.width
        height: 22

        Text {
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width - links.width - 12
            text: Layouts.option(root.current).detail
            elide: Text.ElideRight
            color: Theme.dim
            font.family: Theme.font
            font.pixelSize: Theme.fontSize - 3
        }

        Row {
            id: links

            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            spacing: 16

            Repeater {
                model: root.extras[root.current] ?? []

                Text {
                    required property var modelData

                    text: modelData[0]
                    color: linkArea.containsMouse ? Theme.text : Theme.border
                    font.family: Theme.font
                    font.pixelSize: Theme.fontSize - 3

                    MouseArea {
                        id: linkArea
                        anchors.fill: parent
                        anchors.margins: -4
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: Layouts.tell(parent.modelData[1])
                    }
                }
            }
        }
    }

    Rectangle {
        width: parent.width
        height: 1
        color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.12)
    }

    Column {
        width: parent.width
        spacing: 5

        Repeater {
            model: (root.keys[root.current] ?? []).concat(root.commonKeys)

            Item {
                id: line

                required property var modelData

                width: parent.width
                height: 18

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: line.modelData[0]
                    color: Theme.text
                    opacity: 0.8
                    font.family: Theme.font
                    font.pixelSize: Theme.fontSize - 3
                }

                Text {
                    x: 150
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width - x
                    text: line.modelData[1]
                    elide: Text.ElideRight
                    color: Theme.dim
                    font.family: Theme.font
                    font.pixelSize: Theme.fontSize - 3
                }
            }
        }
    }
}
