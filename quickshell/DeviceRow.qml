import QtQuick

// One device in the system panel: its icon and name, a note at the right.
// (A file of its own: a component declared inside a panel is not known to a
// bar that reloads, only to one that starts.)
Box {
    id: device

    required property var modelData   // from the Repeater
    property string icon: ""
    property string name: ""
    property string note: ""
    property bool current: false
    property bool clickable: false
    signal chosen()

    width: parent.width
    height: 28
    radius: Style.radiusSmall
    color: clickable && deviceArea.containsMouse ? Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.08) : "transparent"

    Text {
        x: 4
        width: 22
        anchors.verticalCenter: parent.verticalCenter
        horizontalAlignment: Text.AlignHCenter
        text: device.icon
        color: device.current ? Theme.border : Theme.text
        font.family: Theme.font
        font.pixelSize: Theme.fontSize
    }

    Text {
        x: 38
        width: parent.width - 46 - deviceNote.implicitWidth - 12
        anchors.verticalCenter: parent.verticalCenter
        text: device.name
        textFormat: Text.PlainText
        elide: Text.ElideRight
        color: Theme.text
        font.family: Theme.font
        font.pixelSize: Theme.fontSize - 2
    }

    Text {
        id: deviceNote
        anchors.right: parent.right
        anchors.rightMargin: 6
        anchors.verticalCenter: parent.verticalCenter
        text: device.note
        color: device.current ? Theme.border : Theme.dim
        font.family: Theme.font
        font.pixelSize: Theme.fontSize - 4
    }

    MouseArea {
        id: deviceArea
        anchors.fill: parent
        enabled: device.clickable
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: device.chosen()
    }
}
