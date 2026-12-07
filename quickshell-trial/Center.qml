import QtQuick
import Quickshell
import Quickshell.Services.Pipewire

// The middle of the bar: the window title, which gives way to a volume or
// brightness meter for a moment whenever either one changes.
Item {
    id: root

    required property string title

    property string kind: "volume"
    property bool showing: false
    property bool settled: false   // false while the first values arrive at startup

    readonly property var sink: Pipewire.defaultAudioSink
    readonly property real volume: sink?.audio?.volume ?? 0
    readonly property bool muted: sink?.audio?.muted ?? false

    readonly property real brightness: Backlight.level

    readonly property bool off: kind === "volume" && muted
    readonly property real level: Math.max(0, Math.min(1, kind === "volume" ? volume : brightness))
    readonly property string icon: {
        if (kind === "brightness")
            return String.fromCodePoint(0xF00DF);
        if (muted)
            return String.fromCodePoint(0xF0581);
        return String.fromCodePoint(volume < 0.34 ? 0xF057F : volume < 0.67 ? 0xF0580 : 0xF057E);
    }

    function flash(what) {
        if (!settled)
            return;
        kind = what;
        showing = true;
        hide.restart();
    }

    onVolumeChanged: flash("volume")
    onMutedChanged: flash("volume")
    onBrightnessChanged: flash("brightness")

    // the sink only reports its volume while something is tracking it
    PwObjectTracker {
        objects: root.sink ? [root.sink] : []
    }

    // live output level, drawn inside the volume meter while it is on screen
    PwNodePeakMonitor {
        id: peak
        node: root.sink
        enabled: root.showing && root.kind === "volume" && !root.muted
    }

    Timer {
        interval: 2000
        running: true
        onTriggered: root.settled = true
    }

    Timer {
        id: hide
        interval: 1400
        onTriggered: root.showing = false
    }

    Text {
        anchors.horizontalCenter: parent.horizontalCenter
        y: (parent.height - height) / 2 - (root.showing ? 10 : 0)
        width: Math.min(implicitWidth, parent.width)
        text: root.title
        textFormat: Text.PlainText
        elide: Text.ElideRight
        color: Theme.text
        font.family: Theme.font
        font.pixelSize: Theme.fontSize
        opacity: root.showing ? 0 : 1
        Behavior on y { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
        Behavior on opacity { NumberAnimation { duration: 160 } }
    }

    Row {
        anchors.horizontalCenter: parent.horizontalCenter
        y: (parent.height - height) / 2 + (root.showing ? 0 : 10)
        height: parent.height
        spacing: 14
        opacity: root.showing ? 1 : 0
        Behavior on y { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
        Behavior on opacity { NumberAnimation { duration: 160 } }

        Text {
            anchors.verticalCenter: parent.verticalCenter
            width: 22
            horizontalAlignment: Text.AlignHCenter
            text: root.icon
            color: root.off ? Theme.border : Theme.text
            font.family: Theme.font
            font.pixelSize: Theme.fontSize + 2
        }

        Item {
            anchors.verticalCenter: parent.verticalCenter
            width: 240
            height: 4

            Rectangle {
                anchors.fill: parent
                color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.2)
            }

            Rectangle {
                id: fill
                width: parent.width * root.level
                height: parent.height
                color: root.off ? Theme.dim : Theme.text
                Behavior on width { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
                Behavior on color { ColorAnimation { duration: 140 } }
            }

            Rectangle {
                visible: peak.enabled
                width: fill.width * Math.max(0, Math.min(1, peak.peak))
                height: parent.height
                color: Theme.border
                Behavior on width { NumberAnimation { duration: 70 } }
            }
        }

        Text {
            anchors.verticalCenter: parent.verticalCenter
            width: 48
            text: root.off ? "muted" : Math.round(root.level * 100) + "%"
            color: root.off ? Theme.border : Theme.text
            font.family: Theme.font
            font.pixelSize: Theme.fontSize - 2
        }
    }
}
