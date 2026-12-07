import QtQuick

// A thin draggable level: icon, track, percentage. Scroll works too.
// The handle is a small bar, or a round knob in a round style.
Item {
    id: root

    property string icon: ""
    property real value: 0          // 0..1, what to show
    property bool dimmed: false
    signal moved(real value)        // the user asked for this level
    signal iconClicked()

    height: 30

    Text {
        id: glyph
        width: 26
        anchors.verticalCenter: parent.verticalCenter
        horizontalAlignment: Text.AlignHCenter
        text: root.icon
        color: root.dimmed ? Theme.border : Theme.text
        font.family: Theme.font
        font.pixelSize: Theme.fontSize + 2

        MouseArea {
            anchors.fill: parent
            anchors.margins: -4
            cursorShape: Qt.PointingHandCursor
            onClicked: root.iconClicked()
        }
    }

    Item {
        id: track

        anchors.left: glyph.right
        anchors.leftMargin: 12
        anchors.right: percent.left
        anchors.rightMargin: 12
        height: parent.height

        Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width
            height: Style.track
            radius: Style.pill(height)
            color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.2)
        }

        Rectangle {
            id: fill
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width * Math.max(0, Math.min(1, root.value))
            height: Style.track
            radius: Style.pill(height)
            color: root.dimmed ? Theme.dim : Theme.text
            Behavior on width { enabled: !area.pressed; NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
        }

        Rectangle {
            x: fill.width - width / 2
            anchors.verticalCenter: parent.verticalCenter
            readonly property bool held: area.pressed || area.containsMouse
            width: Style.soft ? height : held ? 4 : 2
            height: Style.soft ? (held ? 18 : 14) : held ? 16 : 10
            radius: Style.pill(height)
            color: Theme.text
            Behavior on height { NumberAnimation { duration: 100 } }
        }

        MouseArea {
            id: area
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onPressed: mouse => root.moved(Math.max(0, Math.min(1, mouse.x / width)))
            onPositionChanged: mouse => {
                if (pressed)
                    root.moved(Math.max(0, Math.min(1, mouse.x / width)));
            }
            onWheel: wheel => root.moved(Math.max(0, Math.min(1, root.value + (wheel.angleDelta.y > 0 ? 0.05 : -0.05))))
        }
    }

    Text {
        id: percent
        width: 44
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        horizontalAlignment: Text.AlignRight
        text: Math.round(root.value * 100) + "%"
        color: Theme.text
        font.family: Theme.font
        font.pixelSize: Theme.fontSize - 2
    }
}
