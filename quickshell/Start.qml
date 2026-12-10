import QtQuick

// Where to begin: the magnifier that ends the bar opens the launcher, which
// hangs from it as one piece (Launcher.qml draws the two as a single shape).
// The button reaches into the corner of the screen, so that throwing the
// pointer up there and clicking is enough.
Item {
    id: root

    required property var popup    // the bar's shared tooltip
    readonly property string tooltip: "Search apps and windows\n<span alpha='50%'>Super + Space</span>"
    readonly property bool lit: area.containsMouse || Desk.launcherOpen

    Text {
        anchors.centerIn: parent
        text: String.fromCodePoint(0xF0349)
        color: root.lit ? Theme.border : Theme.text
        font.family: Theme.font
        font.pixelSize: Theme.fontSize + 3
        scale: area.pressed ? 0.88 : 1
        Behavior on color { ColorAnimation { duration: 150 } }
        Behavior on scale { NumberAnimation { duration: 90 } }
    }

    MouseArea {
        id: area
        anchors.fill: parent
        // out to the screen's top and side, past the room around a floating bar
        anchors.topMargin: -root.y
        anchors.rightMargin: -Style.startGap
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onEntered: root.popup.show(root)
        onExited: root.popup.hide(root)
        onClicked: {
            root.popup.hide(root);
            Desk.launcherRequested();
        }
    }
}
