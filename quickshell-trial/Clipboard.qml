import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

// Clipboard history: what cliphist has kept, newest first, with the whole
// entry (text or picture) shown beside the list. Type to narrow it down.
//   enter         put it on the clipboard and paste it into the window
//   shift+enter   only put it on the clipboard
//   ctrl+d        forget the entry
// cliphist itself keeps recording in the background (started by Hyprland).
PanelWindow {
    id: root

    property bool open: false
    property string query: ""
    property int index: 0
    property var entries: []      // { id, text, image, kind, size, weight }
    property var pending: null    // what to do once the panel has gone

    // the entry shown in full on the right
    property string shownId: ""
    property string shownText: ""
    property string shownImage: ""
    property bool again: false

    readonly property var results: {
        const q = query.trim().toLowerCase();
        if (q === "")
            return entries;
        return entries.filter(e => e.text.toLowerCase().includes(q));
    }
    readonly property var current: results[index] ?? null

    function parse(text) {
        const list = [];
        for (const line of text.split("\n")) {
            const tab = line.indexOf("\t");
            if (tab < 1)
                continue;
            const id = line.slice(0, tab);
            const rest = line.slice(tab + 1);
            if (!/^\d+$/.test(id) || rest.startsWith("<meta http-equiv="))
                continue;
            const m = rest.match(/^\[\[ binary data (.+?) (png|jpe?g|bmp|gif|webp) (\d+x\d+) \]\]$/);
            if (m)
                list.push({ id: id, image: true, kind: m[2], size: m[3], weight: m[1], text: "Picture  " + m[3] + "  " + m[2] + "  " + m[1] });
            else
                list.push({ id: id, image: false, text: rest.replace(/\s+/g, " ").trim() });
        }
        return list;
    }

    function show() {
        query = "";
        input.text = "";
        index = 0;
        pending = null;
        shownId = "";
        lister.running = true;
        open = true;
        input.forceActiveFocus();
    }

    function close() {
        open = false;
    }

    function move(delta) {
        if (results.length === 0)
            return;
        index = Math.max(0, Math.min(results.length - 1, index + delta));
    }

    // Hyprland hands the keyboard back to the window once this panel is gone,
    // so the paste waits for that.
    function take(entry, paste) {
        if (!entry)
            return;
        const copy = "printf '%s\\t' " + entry.id + " | cliphist decode | wl-copy";
        pending = () => Quickshell.execDetached(["sh", "-c", paste ? copy + " && sleep 0.15 && wtype -M shift -k Insert -m shift" : copy]);
        close();
    }

    function forget(entry) {
        if (!entry)
            return;
        entries = entries.filter(e => e.id !== entry.id);
        index = Math.min(index, Math.max(0, results.length - 1));
        Quickshell.execDetached(["sh", "-c", "printf '%s\\t' " + entry.id + " | cliphist delete"]);
    }

    function look() {
        if (viewer.running) {
            again = true;
            return;
        }
        const entry = current;
        if (!entry || !open)
            return;
        // text comes back on stdout; a picture is written to a private folder and its path comes back
        viewer.command = ["sh", "-c", entry.image
            ? "d=\"${XDG_RUNTIME_DIR:-/tmp}/quickshell-clipboard\"; mkdir -p -m 700 \"$d\"; f=\"$d/$1.$2\"; [ -s \"$f\" ] || printf '%s\\t' \"$1\" | cliphist decode > \"$f\"; printf '%s\\n%s' \"$1\" \"$f\""
            : "printf '%s\\n' \"$1\"; printf '%s\\t' \"$1\" | cliphist decode | head -c 12000",
            "look", entry.id, entry.kind ?? ""];
        viewer.running = true;
    }

    onCurrentChanged: soon.restart()
    onVisibleChanged: {
        if (!visible && pending)
            afterUnmap.restart();
    }

    screen: Desk.screen
    visible: open || (backdrop.opacity > 0 && !pending)
    color: "transparent"
    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "quickshell:clipboard"
    WlrLayershell.keyboardFocus: open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    IpcHandler {
        target: "clipboard"

        function toggle(): void {
            root.open ? root.close() : root.show();
        }
    }

    Connections {
        target: Desk

        function onClipboardRequested() {
            root.show();
        }
    }

    Process {
        id: lister
        command: ["cliphist", "list"]
        stdout: StdioCollector {
            onStreamFinished: {
                root.entries = root.parse(text);
                root.index = 0;
                soon.restart();
            }
        }
    }

    Process {
        id: viewer
        stdout: StdioCollector {
            onStreamFinished: {
                const cut = text.indexOf("\n");
                const id = cut < 0 ? text : text.slice(0, cut);
                const entry = root.entries.find(e => e.id === id);
                if (entry) {
                    root.shownId = id;
                    root.shownText = entry.image ? "" : text.slice(cut + 1);
                    root.shownImage = entry.image ? "file://" + text.slice(cut + 1) : "";
                }
            }
        }
        onExited: {
            if (root.again || (root.current && root.current.id !== root.shownId)) {
                root.again = false;
                soon.restart();
            }
        }
    }

    // not one decode per row while the selection runs down the list
    Timer {
        id: soon
        interval: 50
        onTriggered: root.look()
    }

    Timer {
        id: afterUnmap
        interval: 60
        onTriggered: {
            const action = root.pending;
            root.pending = null;
            if (action)
                action();
        }
    }

    Rectangle {
        id: backdrop

        anchors.fill: parent
        color: Qt.darker(Theme.base, 1.6)
        opacity: root.open ? 0.55 : 0
        Behavior on opacity { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }

        MouseArea {
            anchors.fill: parent
            onClicked: root.close()
        }
    }

    Rectangle {
        id: box

        anchors.centerIn: parent
        width: 1040
        height: 580
        radius: Style.radiusLarge
        color: Style.surface
        border.color: Style.outline
        border.width: 1
        opacity: root.open ? 1 : 0
        scale: root.open ? 1 : 0.97
        Behavior on opacity { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
        Behavior on scale { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }

        Shadow {
            depth: 3
        }

        MouseArea {
            anchors.fill: parent   // clicks inside the box do not close it
        }

        // ---- search field ----
        Text {
            x: 22
            anchors.verticalCenter: input.verticalCenter
            text: String.fromCodePoint(0xF014C)
            color: Theme.dim
            font.family: Theme.font
            font.pixelSize: 22
        }

        TextInput {
            id: input

            x: 58
            width: parent.width - 200
            height: 62
            verticalAlignment: TextInput.AlignVCenter
            focus: true
            clip: true
            color: Theme.text
            selectionColor: Theme.border
            font.family: Theme.font
            font.pixelSize: 20
            onTextEdited: {
                root.query = text;
                root.index = 0;
            }

            Keys.onPressed: event => {
                const ctrl = event.modifiers & Qt.ControlModifier;
                event.accepted = true;
                if (event.key === Qt.Key_Escape)
                    root.close();
                else if (event.key === Qt.Key_Down || (ctrl && (event.key === Qt.Key_J || event.key === Qt.Key_N)))
                    root.move(1);
                else if (event.key === Qt.Key_Up || (ctrl && (event.key === Qt.Key_K || event.key === Qt.Key_P)))
                    root.move(-1);
                else if (event.key === Qt.Key_PageDown)
                    root.move(10);
                else if (event.key === Qt.Key_PageUp)
                    root.move(-10);
                else if (ctrl && event.key === Qt.Key_D)
                    root.forget(root.current);
                else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter)
                    root.take(root.current, !(event.modifiers & Qt.ShiftModifier));
                else
                    event.accepted = false;
            }

            Text {
                visible: input.text === ""
                anchors.verticalCenter: parent.verticalCenter
                text: "Search the clipboard history"
                color: Theme.dim
                opacity: 0.6
                font: input.font
            }
        }

        Text {
            anchors.right: parent.right
            anchors.rightMargin: 22
            anchors.verticalCenter: input.verticalCenter
            text: root.query.trim() === "" ? root.entries.length + " kept" : root.results.length + " of " + root.entries.length
            color: Theme.dim
            font.family: Theme.font
            font.pixelSize: Theme.fontSize - 3
        }

        Rectangle {
            y: 62
            width: parent.width
            height: 1
            color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.12)
        }

        // ---- entries ----
        ListView {
            id: list

            x: 8
            y: 71
            width: 420
            height: parent.height - 79
            clip: true
            model: root.results
            currentIndex: root.index
            boundsBehavior: Flickable.StopAtBounds
            highlightMoveDuration: 110
            highlightResizeDuration: 0
            highlight: Rectangle {
                radius: Style.radiusSmall
                color: Qt.rgba(Theme.border.r, Theme.border.g, Theme.border.b, 0.28)
            }

            delegate: Item {
                id: row

                required property var modelData
                required property int index

                width: list.width
                height: 36

                Text {
                    x: 12
                    width: 22
                    anchors.verticalCenter: parent.verticalCenter
                    horizontalAlignment: Text.AlignHCenter
                    text: String.fromCodePoint(row.modelData.image ? 0xF02E9 : 0xF09A8)
                    color: Theme.dim
                    font.family: Theme.font
                    font.pixelSize: Theme.fontSize
                }

                Text {
                    x: 46
                    width: parent.width - 60
                    anchors.verticalCenter: parent.verticalCenter
                    text: row.modelData.text
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    color: row.modelData.image ? Theme.dim : Theme.text
                    font.family: Theme.font
                    font.pixelSize: Theme.fontSize - 2
                }

                MouseArea {
                    anchors.fill: parent
                    hoverEnabled: true
                    onPositionChanged: {
                        if (root.index !== row.index)
                            root.index = row.index;
                    }
                    onClicked: root.take(row.modelData, true)
                }
            }
        }

        Text {
            visible: root.open && root.results.length === 0 && !lister.running
            anchors.centerIn: list
            text: root.entries.length ? "nothing matches" : "nothing copied yet"
            color: Theme.dim
            font.family: Theme.font
            font.pixelSize: Theme.fontSize - 2
        }

        Rectangle {
            x: 436
            y: 63
            width: 1
            height: parent.height - 64
            color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.12)
        }

        // ---- the whole entry ----
        Item {
            id: pane

            readonly property bool fresh: root.current !== null && root.current.id === root.shownId

            x: 437
            y: 63
            width: parent.width - 438
            height: parent.height - 64

            Text {
                visible: pane.fresh && !root.current.image
                x: 22
                y: 20
                width: parent.width - 44
                height: parent.height - 88
                clip: true
                text: root.shownText
                textFormat: Text.PlainText
                wrapMode: Text.Wrap
                elide: Text.ElideRight
                color: Theme.text
                font.family: Theme.font
                font.pixelSize: Theme.fontSize - 2
                lineHeight: 1.15
            }

            Item {
                id: stage

                visible: pane.fresh && root.current.image
                x: 22
                y: 22
                width: parent.width - 44
                height: parent.height - 94

                Image {
                    id: picture
                    anchors.centerIn: parent
                    width: Math.min(stage.width, implicitWidth)
                    height: Math.min(stage.height, implicitHeight)
                    source: stage.visible ? root.shownImage : ""
                    fillMode: Image.PreserveAspectFit
                    asynchronous: true
                    cache: false

                    Rectangle {
                        anchors.centerIn: parent
                        z: -1
                        width: picture.paintedWidth + 2
                        height: picture.paintedHeight + 2
                        color: Qt.darker(Theme.base, 1.3)
                        border.color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.18)
                        border.width: 1

                        Shadow {
                            depth: 1.5
                        }
                    }
                }
            }

            Column {
                x: 22
                width: parent.width - 44
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 18
                spacing: 8

                Text {
                    width: parent.width
                    visible: pane.fresh
                    text: {
                        const entry = root.current;
                        if (!entry || !pane.fresh)
                            return "";
                        if (entry.image)
                            return "Picture  ·  " + entry.size + "  ·  " + entry.kind + "  ·  " + entry.weight;
                        const lines = root.shownText.split("\n").length;
                        return root.shownText.length >= 12000 ? "Long text, start shown" : root.shownText.length + " characters" + (lines > 1 ? "  ·  " + lines + " lines" : "");
                    }
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    color: Theme.text
                    font.family: Theme.font
                    font.pixelSize: Theme.fontSize - 1
                }

                Text {
                    width: parent.width
                    text: root.current ? "enter  paste     shift+enter  copy only     ctrl+d  forget" : ""
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    color: Theme.dim
                    font.family: Theme.font
                    font.pixelSize: Theme.fontSize - 3
                }
            }
        }
    }
}
