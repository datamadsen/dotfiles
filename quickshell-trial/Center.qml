import QtQuick

// The middle of the bar: the focused window's title. Hovering it opens the
// arrangement choices for the workspace.
Item {
    id: root

    required property string title
    property var popup: null
    readonly property real textWidth: label.width

    Text {
        id: label
        anchors.centerIn: parent
        width: Math.min(implicitWidth, parent.width)
        text: root.title
        textFormat: Text.PlainText
        elide: Text.ElideRight
        color: Theme.text
        font.family: Theme.font
        font.pixelSize: Theme.fontSize
    }

    MouseArea {
        anchors.centerIn: parent
        width: label.width + 24
        height: parent.height
        hoverEnabled: true
        onEntered: root.popup?.show(root)
        onExited: root.popup?.hide(root)
        onClicked: root.popup?.click(root)
    }
}
