import QtQuick

// The middle of the bar: the focused window's title.
Item {
    id: root

    required property string title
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
}
