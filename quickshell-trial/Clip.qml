import QtQuick
import QtQuick.Effects

// Cuts its children to rounded corners: for pictures and live window
// thumbnails, which a Rectangle's radius does not reach. With a radius of 0
// it is a plain clipping Item and costs nothing extra.
Item {
    id: root

    property real radius: Style.radiusMid
    default property alias content: inner.data

    clip: true
    layer.enabled: radius > 0
    layer.smooth: true
    layer.effect: MultiEffect {
        maskEnabled: true
        maskSource: mask
        maskThresholdMin: 0.5
        maskSpreadAtMin: 1
    }

    Item {
        id: inner
        anchors.fill: parent
    }

    Item {
        id: mask

        anchors.fill: parent
        visible: false
        layer.enabled: root.radius > 0
        layer.smooth: true

        Rectangle {
            anchors.fill: parent
            radius: root.radius
            color: "black"
        }
    }
}
