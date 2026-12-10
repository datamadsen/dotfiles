import QtQuick

// The notifications that are still waiting, newest first, under the bell.
BarPopup {
    id: root

    panelWidth: 420
    // the toasts step aside while the list is open: it shows the same ones
    onShownChanged: Notifs.listOpen = shown

    component Link: Text {
        id: link

        property bool on: false
        signal clicked()

        color: on ? Theme.border : linkArea.containsMouse ? Theme.text : Theme.dim
        font.family: Theme.font
        font.pixelSize: Theme.fontSize - 4
        Behavior on color { ColorAnimation { duration: 120 } }

        MouseArea {
            id: linkArea
            anchors.fill: parent
            anchors.margins: -6
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: link.clicked()
        }
    }

    Item {
        width: parent.width
        height: title.implicitHeight

        Text {
            id: title
            text: "Notifications"
            color: Theme.text
            font.family: Theme.font
            font.pixelSize: Theme.fontSize + 2
        }

        Text {
            anchors.left: title.right
            anchors.leftMargin: 10
            anchors.baseline: title.baseline
            visible: Notifs.count > 0
            text: Notifs.count
            color: Theme.dim
            font.family: Theme.font
            font.pixelSize: Theme.fontSize - 2
        }

        Row {
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            spacing: 18

            Link {
                text: Notifs.dnd ? "Do not disturb on" : "Do not disturb"
                on: Notifs.dnd
                onClicked: Notifs.dnd = !Notifs.dnd
            }

            Link {
                visible: Notifs.count > 0
                text: "Clear all"
                onClicked: Notifs.clear()
            }
        }
    }

    Text {
        visible: Notifs.count === 0
        width: parent.width
        topPadding: 14
        bottomPadding: 14
        horizontalAlignment: Text.AlignHCenter
        text: Notifs.dnd ? "Nothing waiting  ·  new ones stay quiet" : "Nothing waiting"
        color: Theme.dim
        font.family: Theme.font
        font.pixelSize: Theme.fontSize - 3
    }

    Flickable {
        visible: Notifs.count > 0
        width: parent.width
        height: Math.min(cards.height, 560)
        contentHeight: cards.height
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        Column {
            id: cards

            width: parent.width
            spacing: 8

            Repeater {
                model: Notifs.list

                NotificationCard {
                    required property var modelData

                    note: modelData
                    flat: true
                    bodyLines: 3
                    width: cards.width
                    onDismissed: {
                        if (note?.tracked)
                            note.dismiss();
                    }
                }
            }
        }
    }
}
