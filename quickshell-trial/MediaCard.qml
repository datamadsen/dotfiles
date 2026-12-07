import QtQuick
import Quickshell.Services.Mpris

// What is playing: cover, title and who it is by, previous / play-pause /
// next, and how far along it is (click the line to jump). It follows the
// players that announce themselves on the session bus: browsers, Plex, mpv.
// With several, the one that is playing wins; its name on the right switches.
Item {
    id: root

    property bool active: true       // only keep time while someone is looking
    property int chosen: 0           // which player, when none of them is playing

    readonly property var players: Mpris.players.values
    readonly property var player: players.find(p => p.isPlaying) ?? players[chosen % Math.max(1, players.length)] ?? null
    readonly property bool available: player !== null
    readonly property real part: player && player.length > 0 ? Math.max(0, Math.min(1, player.position / player.length)) : 0

    function clock(seconds) {
        const s = Math.max(0, Math.floor(seconds));
        const h = Math.floor(s / 3600);
        const m = Math.floor(s % 3600 / 60);
        const rest = String(s % 60).padStart(2, "0");
        return h > 0 ? h + ":" + String(m).padStart(2, "0") + ":" + rest : m + ":" + rest;
    }

    implicitHeight: 72

    // players only say where they are when asked
    Timer {
        interval: 1000
        repeat: true
        running: root.active && root.player !== null && root.player.isPlaying
        triggeredOnStart: true
        onTriggered: root.player.positionChanged()
    }

    component Control: Text {
        id: control

        property bool enabled: true
        signal clicked()

        color: !enabled ? Theme.dim : controlArea.containsMouse ? Theme.border : Theme.text
        opacity: enabled ? 1 : 0.4
        font.family: Theme.font
        Behavior on color { ColorAnimation { duration: 120 } }

        MouseArea {
            id: controlArea
            anchors.fill: parent
            anchors.margins: -6
            hoverEnabled: true
            cursorShape: control.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
            onClicked: {
                if (control.enabled)
                    control.clicked();
            }
        }
    }

    // ---- cover ----
    Rectangle {
        id: cover

        width: 72
        height: 72
        radius: Style.radiusMid
        color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.1)

        Text {
            anchors.centerIn: parent
            visible: art.status !== Image.Ready
            text: String.fromCodePoint(0xF075A)
            color: Theme.dim
            font.family: Theme.font
            font.pixelSize: 30
        }

        Clip {
            anchors.fill: parent
            radius: cover.radius

            Image {
                id: art
                anchors.fill: parent
                source: root.player?.trackArtUrl ?? ""
                sourceSize.width: 144
                sourceSize.height: 144
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
            }
        }
    }

    // ---- what and who ----
    Text {
        id: title
        anchors.left: cover.right
        anchors.leftMargin: 14
        anchors.right: parent.right
        y: -2
        text: root.player?.trackTitle || "Nothing playing"
        textFormat: Text.PlainText
        elide: Text.ElideRight
        color: Theme.text
        font.family: Theme.font
        font.pixelSize: Theme.fontSize - 1
    }

    Text {
        id: by
        anchors.left: title.left
        anchors.right: source.left
        anchors.rightMargin: 10
        anchors.top: title.bottom
        anchors.topMargin: 1
        text: [root.player?.trackArtist ?? "", root.player?.trackAlbum ?? ""].filter(s => s !== "").join("  ·  ")
        textFormat: Text.PlainText
        elide: Text.ElideRight
        color: Theme.dim
        font.family: Theme.font
        font.pixelSize: Theme.fontSize - 4
    }

    // which player; a click moves on to the next when there are several
    Text {
        id: source
        anchors.right: parent.right
        anchors.baseline: by.baseline
        text: (root.player?.identity ?? "") + (root.players.length > 1 ? "  " + (root.players.indexOf(root.player) + 1) + "/" + root.players.length : "")
        textFormat: Text.PlainText
        color: sourceArea.containsMouse && root.players.length > 1 ? Theme.text : Theme.dim
        opacity: 0.8
        font.family: Theme.font
        font.pixelSize: Theme.fontSize - 5

        MouseArea {
            id: sourceArea
            anchors.fill: parent
            anchors.margins: -5
            hoverEnabled: true
            onClicked: root.chosen = (root.players.indexOf(root.player) + 1) % Math.max(1, root.players.length)
        }
    }

    // ---- controls ----
    Row {
        id: controls
        anchors.left: title.left
        anchors.bottom: line.top
        anchors.bottomMargin: 7
        spacing: 16

        Control {
            anchors.verticalCenter: parent.verticalCenter
            text: String.fromCodePoint(0xF04AE)
            font.pixelSize: Theme.fontSize + 2
            enabled: root.player?.canGoPrevious ?? false
            onClicked: root.player.previous()
        }

        Control {
            anchors.verticalCenter: parent.verticalCenter
            text: String.fromCodePoint(root.player?.isPlaying ? 0xF03E4 : 0xF040A)
            font.pixelSize: Theme.fontSize + 8
            enabled: root.player?.canTogglePlaying ?? false
            onClicked: root.player.togglePlaying()
        }

        Control {
            anchors.verticalCenter: parent.verticalCenter
            text: String.fromCodePoint(0xF04AD)
            font.pixelSize: Theme.fontSize + 2
            enabled: root.player?.canGoNext ?? false
            onClicked: root.player.next()
        }
    }

    Text {
        anchors.right: parent.right
        anchors.verticalCenter: controls.verticalCenter
        visible: (root.player?.length ?? 0) > 0
        text: root.player ? root.clock(root.player.position) + " / " + root.clock(root.player.length) : ""
        color: Theme.dim
        font.family: Theme.font
        font.pixelSize: Theme.fontSize - 5
    }

    // ---- how far along ----
    Rectangle {
        id: line
        anchors.left: title.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        height: Style.track
        radius: Style.pill(height)
        color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.12)

        Rectangle {
            width: parent.width * root.part
            height: parent.height
            radius: parent.radius
            color: Theme.text
        }

        MouseArea {
            anchors.fill: parent
            anchors.margins: -7
            enabled: (root.player?.canSeek ?? false) && root.player.length > 0
            cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
            onClicked: mouse => root.player.position = Math.max(0, Math.min(1, (mouse.x - 7) / line.width)) * root.player.length
        }
    }
}
