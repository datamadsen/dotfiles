import QtQuick
import Quickshell.Services.Notifications

// One notification: who it is from and when, what it says, and its actions as
// quiet links. A click opens it (its default action) and dismisses it; the
// cross only dismisses. Used for the toasts and for the list in the panel.
Rectangle {
    id: root

    required property var note
    property bool flat: false        // inside the panel: no border or shadow of its own
    property int bodyLines: 4
    readonly property bool critical: note?.urgency === NotificationUrgency.Critical
    readonly property bool hovered: hover.hovered
    readonly property string picture: Notifs.icon(note)
    readonly property var extras: (note?.actions ?? []).filter(a => a.identifier !== "default" && a.text !== "")

    signal dismissed()

    implicitHeight: content.height + 24
    radius: flat ? Style.radiusMid : Style.radius
    color: flat ? Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, hover.hovered ? 0.1 : 0.05) : Style.surface
    border.color: critical ? Theme.border : flat ? "transparent" : Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.18)
    border.width: 1
    Behavior on color { ColorAnimation { duration: 120 } }

    HoverHandler {
        id: hover
    }

    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onClicked: mouse => {
            if (mouse.button === Qt.LeftButton && root.note)
                Notifs.open(root.note);
            else
                root.dismissed();
        }
    }

    Clip {
        id: picture

        x: 12
        y: 12
        width: 36
        height: 36
        radius: Style.radiusSmall

        Image {
            id: image
            anchors.fill: parent
            visible: status === Image.Ready
            source: root.picture
            sourceSize.width: 72
            sourceSize.height: 72
            fillMode: Image.PreserveAspectFit
            asynchronous: true
        }

        Rectangle {
            anchors.fill: parent
            visible: !image.visible
            color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.12)

            Text {
                anchors.centerIn: parent
                text: (root.note?.appName || "?").charAt(0).toUpperCase()
                color: Theme.text
                font.family: Theme.font
                font.pixelSize: 20
            }
        }
    }

    Column {
        id: content

        x: 60
        y: 12
        width: parent.width - 72
        spacing: 3

        Item {
            width: parent.width
            height: source.implicitHeight

            Text {
                id: source
                width: parent.width - 60
                text: root.note?.appName ?? ""
                textFormat: Text.PlainText
                elide: Text.ElideRight
                color: root.critical ? Theme.border : Theme.dim
                font.family: Theme.font
                font.pixelSize: Theme.fontSize - 5
            }

            Text {
                anchors.right: parent.right
                visible: !hover.hovered
                text: Notifs.age(root.note)
                color: Theme.dim
                opacity: 0.8
                font.family: Theme.font
                font.pixelSize: Theme.fontSize - 5
            }

            Text {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                visible: hover.hovered
                text: "✕"
                color: cross.containsMouse ? Theme.text : Theme.dim
                font.family: Theme.font
                font.pixelSize: Theme.fontSize - 3

                MouseArea {
                    id: cross
                    anchors.fill: parent
                    anchors.margins: -8
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        if (root.note?.tracked)
                            root.note.dismiss();
                    }
                }
            }
        }

        Text {
            width: parent.width
            visible: text !== ""
            text: root.note?.summary ?? ""
            textFormat: Text.PlainText
            wrapMode: Text.Wrap
            maximumLineCount: 2
            elide: Text.ElideRight
            color: Theme.text
            font.family: Theme.font
            font.pixelSize: Theme.fontSize - 2
        }

        Text {
            width: parent.width
            visible: text !== ""
            text: root.note?.body ?? ""
            textFormat: Text.StyledText
            wrapMode: Text.Wrap
            maximumLineCount: root.bodyLines
            elide: Text.ElideRight
            color: Theme.dim
            linkColor: Theme.text
            font.family: Theme.font
            font.pixelSize: Theme.fontSize - 4
        }

        Row {
            visible: root.extras.length > 0
            topPadding: 5
            spacing: 18

            Repeater {
                model: root.extras

                Text {
                    id: link

                    required property var modelData

                    text: modelData.text
                    textFormat: Text.PlainText
                    color: linkArea.containsMouse ? Theme.text : Theme.dim
                    font.family: Theme.font
                    font.pixelSize: Theme.fontSize - 4
                    font.underline: linkArea.containsMouse
                    Behavior on color { ColorAnimation { duration: 120 } }

                    MouseArea {
                        id: linkArea
                        anchors.fill: parent
                        anchors.margins: -5
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            const note = root.note;
                            link.modelData.invoke();
                            if (note?.tracked && !note.resident)
                                note.dismiss();
                        }
                    }
                }
            }
        }
    }
}
