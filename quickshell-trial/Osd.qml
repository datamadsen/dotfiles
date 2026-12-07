import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Services.Pipewire

// A small level indicator near the bottom of the screen that appears when the
// volume, the mute state or the brightness changes (the media keys, or
// anything else that changes them) and fades out again. It only watches: the
// keys keep doing the work themselves. Clicks pass through it.
PanelWindow {
    id: root

    readonly property var sink: Pipewire.defaultAudioSink
    readonly property var source: Pipewire.defaultAudioSource
    property string kind: "volume"      // volume | brightness | mic
    property bool shown: false
    property bool ready: false          // not for the values read at start-up

    readonly property bool muted: sink?.audio?.muted ?? false
    readonly property bool micMuted: source?.audio?.muted ?? false
    readonly property real level: kind === "brightness" ? Backlight.level : kind === "mic" ? (micMuted ? 0 : 1) : (sink?.audio?.volume ?? 0)
    readonly property bool off: kind === "volume" ? muted : kind === "mic" ? micMuted : false
    readonly property string glyph: {
        if (kind === "brightness")
            return String.fromCodePoint(level < 0.34 ? 0xF00DE : level < 0.67 ? 0xF00DF : 0xF00E0);
        if (kind === "mic")
            return String.fromCodePoint(micMuted ? 0xF036D : 0xF036C);
        if (muted)
            return String.fromCodePoint(0xF0581);
        return String.fromCodePoint(level < 0.34 ? 0xF057F : level < 0.67 ? 0xF0580 : 0xF057E);
    }

    function flash(what) {
        // the system panel has sliders for the same levels: no need to say it twice
        if (!ready || Desk.levelsOpen)
            return;
        kind = what;
        shown = true;
        linger.restart();
    }

    screen: Desk.screen
    anchors.bottom: true
    margins.bottom: 90 - shadow.reach
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "quickshell:osd"
    implicitWidth: box.width + 2 * shadow.reach
    implicitHeight: box.height + 2 * shadow.reach
    color: "transparent"
    visible: shown || box.opacity > 0
    mask: Region {}

    PwObjectTracker {
        objects: [root.sink, root.source].filter(o => o)
    }

    // live output level, drawn inside the volume bar while it is on screen
    PwNodePeakMonitor {
        id: peak
        node: root.sink
        enabled: root.shown && root.kind === "volume" && !root.muted
    }

    Connections {
        target: root.sink?.audio ?? null

        function onVolumeChanged() {
            root.flash("volume");
        }

        function onMutedChanged() {
            root.flash("volume");
        }
    }

    Connections {
        target: root.source?.audio ?? null

        function onMutedChanged() {
            root.flash("mic");
        }
    }

    Connections {
        target: Backlight

        function onLevelChanged() {
            root.flash("brightness");
        }
    }

    Timer {
        interval: 2500
        running: true
        onTriggered: root.ready = true
    }

    Timer {
        id: linger
        interval: 1400
        onTriggered: root.shown = false
    }

    Rectangle {
        id: box

        anchors.centerIn: parent
        width: 300
        height: 52
        radius: Style.pill(height)
        color: Style.surface
        border.color: Style.outline
        border.width: 1
        opacity: root.shown ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: root.shown ? 100 : 260; easing.type: Easing.OutCubic } }
        transform: Translate {
            y: root.shown ? 0 : 8
            Behavior on y { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
        }

        Shadow {
            id: shadow
            depth: 2
        }

        Text {
            id: icon
            x: 16
            width: 26
            anchors.verticalCenter: parent.verticalCenter
            horizontalAlignment: Text.AlignHCenter
            text: root.glyph
            color: root.off ? Theme.border : Theme.text
            font.family: Theme.font
            font.pixelSize: Theme.fontSize + 6
        }

        Rectangle {
            id: track
            anchors.left: icon.right
            anchors.leftMargin: 14
            anchors.right: amount.left
            anchors.rightMargin: 14
            anchors.verticalCenter: parent.verticalCenter
            height: Style.track
            radius: Style.pill(height)
            visible: root.kind !== "mic"
            color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.12)

            Rectangle {
                id: fill
                width: parent.width * Math.max(0, Math.min(1, root.level))
                height: parent.height
                radius: parent.radius
                color: root.off ? Theme.dim : Theme.text
                Behavior on width { NumberAnimation { duration: 90; easing.type: Easing.OutCubic } }
            }

            Rectangle {
                visible: peak.enabled
                width: fill.width * Math.max(0, Math.min(1, peak.peak))
                height: parent.height
                radius: parent.radius
                color: Theme.border
                Behavior on width { NumberAnimation { duration: 70 } }
            }
        }

        Text {
            anchors.left: icon.right
            anchors.leftMargin: 14
            anchors.verticalCenter: parent.verticalCenter
            visible: root.kind === "mic"
            text: root.micMuted ? "Microphone muted" : "Microphone on"
            color: Theme.text
            font.family: Theme.font
            font.pixelSize: Theme.fontSize - 2
        }

        Text {
            id: amount
            anchors.right: parent.right
            anchors.rightMargin: 16
            anchors.verticalCenter: parent.verticalCenter
            width: root.kind === "mic" ? 0 : 46
            visible: root.kind !== "mic"
            horizontalAlignment: Text.AlignRight
            text: root.off ? "muted" : Math.round(root.level * 100) + "%"
            color: root.off ? Theme.dim : Theme.text
            font.family: Theme.font
            font.pixelSize: Theme.fontSize - 3
        }
    }
}
