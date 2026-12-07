import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import Quickshell.Services.Mpris
import Quickshell.Services.Pam

// What the lock screen shows: the theme's wallpaper out of focus, the time
// and date, what is next in the calendar, what is playing (with a pause
// button), the battery and how many notifications wait. The password is
// typed blind: every character adds a block, Enter checks it.
Item {
    id: root

    property bool preview: false     // not really locking: Escape leaves
    property bool leaving: false
    property string problem: ""
    property var next: null          // the next calendar event
    property string battery: ""
    property date now: new Date()

    readonly property var player: Mpris.players.values.find(p => p.isPlaying) ?? null
    readonly property color ink: Theme.text

    signal unlocked()
    signal dismissed()   // preview only

    function submit() {
        if (pam.active || input.text === "")
            return;
        problem = "";
        pam.start();
    }

    function fail(text) {
        problem = text;
        input.text = "";
        shake.restart();
    }

    function day(date) {
        return Qt.formatDate(date, "yyyy-MM-dd");
    }

    function pick(events) {
        const today = day(now);
        const time = Qt.formatTime(now, "HH:mm");
        for (const e of events) {
            if (e.date > today || (e.date === today && (e.time === null || (e.until ?? e.time) >= time)))
                return e;
        }
        return null;
    }

    Component.onCompleted: input.forceActiveFocus()

    PamContext {
        id: pam

        config: "hyprlock"   // the same check hyprlock makes
        onPamMessage: {
            if (responseRequired)
                respond(input.text);
        }
        onCompleted: result => {
            if (result === PamResult.Success) {
                input.text = "";
                root.leaving = true;
                leave.restart();
            } else {
                root.fail(result === PamResult.MaxTries ? "Too many tries" : "Wrong password");
            }
        }
        onError: root.fail("Could not check the password")
    }

    Timer {
        id: leave
        interval: 260
        onTriggered: root.unlocked()
    }

    Timer {
        interval: 1000
        running: true
        repeat: true
        onTriggered: root.now = new Date()
    }

    Process {
        running: true
        command: [Quickshell.shellPath("events.py"), Qt.formatDate(new Date(), "yyyy-MM")]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    root.next = root.pick(JSON.parse(text).events ?? []);
                } catch (e) {}
            }
        }
    }

    Process {
        id: batteryReader
        running: true
        command: ["sh", "-c", "~/.config/waybar/battery.py brief"]
        stdout: StdioCollector {
            onStreamFinished: root.battery = text.trim().replace("Battery: ", "")
        }
    }

    Timer {
        interval: 60000
        running: true
        repeat: true
        onTriggered: batteryReader.running = true
    }

    // ---- the wallpaper, out of focus ----
    Rectangle {
        anchors.fill: parent
        color: Theme.base
    }

    Image {
        id: wallpaper
        anchors.fill: parent
        visible: false
        source: Theme.wallpaper ? "file://" + Theme.wallpaper : ""
        sourceSize.width: 1280
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
    }

    MultiEffect {
        anchors.fill: parent
        source: wallpaper
        visible: wallpaper.status === Image.Ready
        blurEnabled: true
        blur: 1
        blurMax: 64
        scale: root.leaving ? 1.06 : 1.02
        Behavior on scale { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
    }

    Rectangle {
        anchors.fill: parent
        color: Theme.base
        opacity: 0.38
    }

    // ---- everything on top ----
    Item {
        id: front

        anchors.fill: parent
        opacity: root.leaving ? 0 : 1
        scale: root.leaving ? 1.04 : 1
        Behavior on opacity { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
        Behavior on scale { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }

        NumberAnimation on opacity {
            from: 0
            to: 1
            duration: 320
            easing.type: Easing.OutCubic
        }

        Column {
            id: middle

            anchors.horizontalCenter: parent.horizontalCenter
            y: parent.height * 0.24
            spacing: 6

            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: Qt.formatTime(root.now, "HH:mm")
                color: root.ink
                font.family: Theme.font
                font.pixelSize: 168
                font.weight: Font.ExtraLight
            }

            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: Qt.formatDate(root.now, "dddd d MMMM")
                color: root.ink
                opacity: 0.85
                font.family: Theme.font
                font.pixelSize: 26
            }

            // what is next in the calendar
            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                visible: root.next !== null
                topPadding: 22
                spacing: 12

                Rectangle {
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: 5
                    width: 8
                    height: 8
                    radius: Style.pill(height)
                    color: root.next?.colour || Theme.border
                }

                Text {
                    text: {
                        const e = root.next;
                        if (!e)
                            return "";
                        const today = root.day(root.now);
                        const tomorrow = root.day(new Date(root.now.getTime() + 86400000));
                        const when = e.date === today ? "" : e.date === tomorrow ? "tomorrow " : Qt.formatDate(new Date(e.date + "T12:00:00"), "ddd d MMM") + " ";
                        return (when + (e.time ?? (e.date === today ? "today" : ""))).trim() + "   " + e.title;
                    }
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    width: Math.min(implicitWidth, 640)
                    color: root.ink
                    opacity: 0.85
                    font.family: Theme.font
                    font.pixelSize: 18
                }
            }
        }

        // ---- the password ----
        Item {
            id: field

            anchors.horizontalCenter: parent.horizontalCenter
            y: parent.height * 0.66
            width: 420
            height: 56

            SequentialAnimation {
                id: shake
                NumberAnimation { target: field; property: "anchors.horizontalCenterOffset"; to: -14; duration: 50 }
                NumberAnimation { target: field; property: "anchors.horizontalCenterOffset"; to: 12; duration: 70 }
                NumberAnimation { target: field; property: "anchors.horizontalCenterOffset"; to: -8; duration: 70 }
                NumberAnimation { target: field; property: "anchors.horizontalCenterOffset"; to: 0; duration: 60 }
            }

            TextInput {
                id: input
                width: 0
                height: 0
                visible: false
                focus: true
                echoMode: TextInput.NoEcho
                enabled: !pam.active && !root.leaving
                onTextEdited: root.problem = ""
                onAccepted: root.submit()
                Keys.onEscapePressed: {
                    if (text !== "")
                        text = "";
                    else if (root.preview)
                        root.dismissed();
                }
            }

            // One block per character typed. The blocks are all there from the
            // start and only appear in turn: building them anew for every key
            // made the whole row flicker when typing fast.
            Row {
                id: blocks

                readonly property int count: Math.min(input.text.length, 28)

                x: (parent.width - width) / 2
                anchors.verticalCenter: parent.verticalCenter
                spacing: 8
                opacity: pam.active ? 0.45 : 1
                Behavior on x { NumberAnimation { duration: 90; easing.type: Easing.OutCubic } }
                Behavior on opacity { NumberAnimation { duration: 150 } }

                Repeater {
                    model: 28

                    Rectangle {
                        required property int index
                        readonly property bool on: index < blocks.count

                        visible: on
                        width: 9
                        height: 9
                        radius: Style.pill(height)
                        color: root.ink
                        scale: on ? 1 : 0.3
                        Behavior on scale { NumberAnimation { duration: 90; easing.type: Easing.OutCubic } }
                    }
                }
            }

            Text {
                anchors.centerIn: parent
                visible: input.text === ""
                text: root.problem !== "" ? root.problem : pam.active ? "Checking…" : "Type your password"
                color: root.problem !== "" ? Theme.border : root.ink
                opacity: root.problem !== "" ? 1 : 0.45
                font.family: Theme.font
                font.pixelSize: 16
            }

            Rectangle {
                anchors.bottom: parent.bottom
                width: parent.width
                height: 1
                color: root.problem !== "" ? Theme.border : root.ink
                opacity: root.problem !== "" || input.text !== "" ? 0.9 : 0.3
                Behavior on opacity { NumberAnimation { duration: 150 } }
            }
        }

        // ---- what is playing ----
        Row {
            visible: root.player !== null
            x: 36
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 32
            spacing: 14

            Rectangle {
                id: lockCover
                width: 52
                height: 52
                radius: Style.radiusSmall
                color: Qt.rgba(root.ink.r, root.ink.g, root.ink.b, 0.12)

                Clip {
                    anchors.fill: parent
                    radius: lockCover.radius

                    Image {
                        anchors.fill: parent
                        source: root.player?.trackArtUrl ?? ""
                        sourceSize.width: 104
                        sourceSize.height: 104
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                    }
                }
            }

            Column {
                anchors.verticalCenter: parent.verticalCenter
                spacing: 3

                Text {
                    width: Math.min(implicitWidth, 420)
                    text: root.player?.trackTitle ?? ""
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    color: root.ink
                    font.family: Theme.font
                    font.pixelSize: 15
                }

                Text {
                    text: String.fromCodePoint(0xF03E4) + "  pause"
                    color: pauseArea.containsMouse ? Theme.border : root.ink
                    opacity: 0.7
                    font.family: Theme.font
                    font.pixelSize: 13

                    MouseArea {
                        id: pauseArea
                        anchors.fill: parent
                        anchors.margins: -6
                        hoverEnabled: true
                        onClicked: root.player?.pause()
                    }
                }
            }
        }

        // ---- battery and waiting notifications ----
        Column {
            anchors.right: parent.right
            anchors.rightMargin: 36
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 32
            spacing: 6

            Text {
                anchors.right: parent.right
                visible: Notifs.count > 0
                text: String.fromCodePoint(0xF116B) + "  " + Notifs.count + (Notifs.count === 1 ? " notification" : " notifications")
                color: root.ink
                opacity: 0.8
                font.family: Theme.font
                font.pixelSize: 15
            }

            Text {
                anchors.right: parent.right
                text: root.battery
                color: root.ink
                opacity: 0.8
                font.family: Theme.font
                font.pixelSize: 15
            }
        }

        Text {
            visible: root.preview
            anchors.horizontalCenter: parent.horizontalCenter
            y: 28
            text: "preview  ·  nothing is locked  ·  esc leaves, your password leaves with the unlock animation"
            color: root.ink
            opacity: 0.5
            font.family: Theme.font
            font.pixelSize: 13
        }
    }
}
