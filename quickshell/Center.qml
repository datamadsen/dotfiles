import QtQuick

// The middle of the bar: the focused window's title. Hovering it opens the
// arrangement choices for the workspace. While the scratch workspace is out
// a tag before the title says so.
Item {
    id: root

    required property string title
    property var popup: null
    property bool scratch: false
    property real maxWidth: 400    // the room there is between the workspaces and the modules

    width: line.width

    Row {
        id: line
        height: parent.height
        spacing: 10

        Text {
            id: tag
            visible: root.scratch
            anchors.verticalCenter: parent.verticalCenter
            text: "\uf249  Scratch"
            color: Theme.border
            font.family: Theme.font
            font.pixelSize: Theme.fontSize
            font.bold: true
        }

        Rectangle {
            visible: root.scratch && root.title !== ""
            anchors.verticalCenter: parent.verticalCenter
            width: 1
            height: 14
            color: Theme.text
            opacity: 0.16
        }

        Text {
            id: label
            visible: root.title !== ""
            anchors.verticalCenter: parent.verticalCenter
            width: Math.min(implicitWidth, root.maxWidth - (root.scratch ? tag.width + 21 : 0))
            text: root.title
            textFormat: Text.PlainText
            elide: Text.ElideRight
            color: Theme.text
            font.family: Theme.font
            font.pixelSize: Theme.fontSize
        }
    }

    MouseArea {
        anchors.centerIn: parent
        width: root.width + 24
        height: parent.height
        hoverEnabled: true
        onEntered: root.popup?.show(root)
        onExited: root.popup?.hide(root)
        onClicked: root.popup?.click(root)
    }
}
