import QtQuick
import Quickshell

// Icon for a launcher result: the app's own icon when it has one, otherwise a
// plain tile with its first letter.
Item {
    id: root

    required property var item   // a launcher result
    property int size: 28

    readonly property string icon: item?.entry?.icon ?? ""
    readonly property string path: icon === "" ? "" : icon.startsWith("/") ? "file://" + icon : Quickshell.iconPath(icon, true)

    width: size
    height: size

    Image {
        id: image
        anchors.fill: parent
        visible: status === Image.Ready
        source: root.path
        sourceSize.width: root.size * 2
        sourceSize.height: root.size * 2
        fillMode: Image.PreserveAspectFit
        asynchronous: true
    }

    Rectangle {
        anchors.fill: parent
        visible: !image.visible
        radius: Style.soft ? Math.min(Style.radiusMid, width / 4) : 0
        color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.12)

        Text {
            anchors.centerIn: parent
            text: root.item?.glyph ? root.item.glyph : root.item?.calc ? "=" : (root.item?.name ?? "?").charAt(0).toUpperCase()
            color: Theme.text
            font.family: Theme.font
            font.pixelSize: root.size * 0.55
        }
    }
}
