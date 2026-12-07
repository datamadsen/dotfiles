import QtQuick

// The middle of the bar: the focused window's title.
Item {
    id: root

    required property string title

    Text {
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
