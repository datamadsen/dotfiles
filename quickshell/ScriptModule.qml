import QtQuick
import Quickshell
import Quickshell.Io

// One "custom/*" module of bar.jsonc: runs its script, shows the JSON it prints,
// and wires up the same click and scroll actions.
Item {
    id: root

    required property var conf   // the module's block from bar.jsonc
    required property var popup    // the bar's shared tooltip popup

    // classes that are painted in the accent colour
    readonly property var accentClasses: ["disabled", "activated", "high", "warning", "critical", "attention", "muted", "disconnected", "no-internet", "notification", "dnd-notification", "connecting"]

    property var info: ({})
    property bool showAlt: false

    readonly property var classes: [].concat(info.class ?? [])
    readonly property bool accent: classes.some(c => accentClasses.includes(c))
    readonly property string tooltip: info.tooltip ?? ""
    readonly property string label: {
        if (showAlt && conf["format-alt"])
            return info.alt ?? "";
        if ((conf.format ?? "{}").includes("{icon}")) {
            const icons = conf["format-icons"] ?? {};
            return info.alt === undefined ? "" : (icons[info.alt] ?? icons.default ?? "");
        }
        return info.text ?? "";
    }

    visible: label !== ""
    width: Math.max(12, text.implicitWidth)

    function run(key) {
        const cmd = conf[key];
        if (!cmd)
            return false;
        Quickshell.execDetached(["sh", "-c", cmd]);
        // the click changed something: ask the script again
        if (!proc.running)
            refresh.restart();
        return true;
    }

    Process {
        id: proc
        // Own process group that dies as a whole: some module scripts are
        // pipelines, and their children would otherwise outlive a bar reload.
        command: ["setsid", "sh", "-c", "trap 'trap - TERM; kill 0' TERM; " + root.conf.exec + " & wait"]
        running: true
        stdout: SplitParser {
            onRead: line => {
                try {
                    root.info = line.trim() === "" ? {} : JSON.parse(line);
                } catch (e) {
                    root.info = { text: line };
                }
            }
        }
    }

    Timer {
        interval: (typeof root.conf.interval === "number" ? root.conf.interval : 0) * 1000
        running: interval > 0
        repeat: true
        onTriggered: proc.running = true
    }

    Timer {
        id: refresh
        interval: 400
        onTriggered: proc.running = true
    }

    // a module that says it is connecting (the headphones) is asked again
    // soon, so the bar notices when it is done
    Timer {
        interval: 2000
        repeat: true
        running: root.classes.includes("connecting")
        onTriggered: {
            if (!proc.running)
                proc.running = true;
        }
    }

    Text {
        id: text
        anchors.centerIn: parent
        text: root.label
        textFormat: Text.PlainText
        color: root.accent ? Theme.border : Theme.text
        font.family: Theme.font
        font.pixelSize: Theme.fontSize
        Behavior on color { ColorAnimation { duration: 200 } }

        SequentialAnimation on opacity {
            running: root.classes.includes("connecting")
            loops: Animation.Infinite
            onStopped: text.opacity = 1
            NumberAnimation { to: 0.25; duration: 500; easing.type: Easing.InOutQuad }
            NumberAnimation { to: 1; duration: 500; easing.type: Easing.InOutQuad }
        }
    }

    // An icon that says "off": a stroke drawn across it, with a sliver of the
    // bar's own colour along one side so that it stands free of the icon, the
    // way the "-off" icons of an icon set are cut. For a module whose script
    // gives it the class "struck" (the font has no trackpad that is off).
    Item {
        visible: root.classes.includes("struck")
        anchors.centerIn: text
        width: Math.round(Theme.fontSize * 1.45)
        height: 4
        rotation: 45

        Rectangle {
            width: parent.width
            height: 2
            radius: 1
            color: Theme.raised
        }

        Rectangle {
            y: 2
            width: parent.width
            height: 2
            radius: 1
            color: text.color
        }
    }

    MouseArea {
        anchors.fill: parent
        anchors.margins: -6
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
        onEntered: root.popup.show(root)
        onExited: root.popup.hide(root)
        onClicked: mouse => {
            if (mouse.button === Qt.LeftButton) {
                // a popup that handles clicks itself (the calendar) comes before the module's action
                if (!(root.popup.click && root.popup.click(root)))
                    root.run("on-click");
            } else if (mouse.button === Qt.MiddleButton) {
                root.run("on-click-middle");
            } else if (!root.run("on-click-right") && root.conf["format-alt-click"] === "click-right") {
                root.showAlt = !root.showAlt;
            }
        }
        onWheel: wheel => {
            // a module without scroll actions hands the wheel to its popup (the calendar pages months)
            if (!root.run(wheel.angleDelta.y > 0 ? "on-scroll-up" : "on-scroll-down") && root.popup.scroll)
                root.popup.scroll(wheel.angleDelta.y > 0 ? -1 : 1);
        }
    }
}
