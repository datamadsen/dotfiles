import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

// Emoji picker: a grid to search and walk through with the arrow keys. The
// ones you use come first next time.
//   enter         type it into the window and put it on the clipboard
//   shift+enter   only put it on the clipboard
// The list (emoji, name, keywords) is the one the old wofi menu carries.
PanelWindow {
    id: root

    property bool open: false
    property string query: ""
    property int index: 0
    property var all: []          // { emoji, name, words }
    property var recent: []       // emoji, most recently used first
    property var pending: null    // what to do once the panel has gone

    readonly property int columns: 12
    readonly property var results: build(query.trim().toLowerCase(), all, recent)
    readonly property var current: results[index] ?? null

    function parse(text) {
        const list = [];
        for (const line of text.split("\n")) {
            const space = line.indexOf(" ");
            if (space < 1)
                continue;
            const rest = line.slice(space + 1).trim();
            // the name comes first, then keywords; the name ends where words start repeating it
            const words = rest.split(" ");
            let end = words.length;
            for (let i = 1; i < words.length; i++) {
                if (words.indexOf(words[i]) < i) {
                    end = i;
                    break;
                }
            }
            list.push({ emoji: line.slice(0, space), name: words.slice(0, Math.min(end, 6)).join(" "), words: rest.toLowerCase() });
        }
        return list;
    }

    function build(q, all, recent) {
        if (q === "") {
            // the ones used before come first
            const used = recent.map(e => all.find(a => a.emoji === e)).filter(a => a);
            return used.concat(all.filter(a => !recent.includes(a.emoji)));
        }
        const parts = q.split(/\s+/);
        const found = [];
        for (const item of all) {
            if (!parts.every(p => item.words.includes(p)))
                continue;
            // a word that starts with what was typed beats one that only contains it; the name beats keywords
            const starts = parts.every(p => (" " + item.words).includes(" " + p));
            const inName = parts.every(p => item.name.includes(p));
            found.push({ item: item, rank: (starts ? 2 : 0) + (inName ? 1 : 0) + (recent.includes(item.emoji) ? 0.5 : 0) - item.name.length * 0.01 });   // and a short name a long one
        }
        found.sort((a, b) => b.rank - a.rank);
        return found.map(f => f.item);
    }

    function show() {
        query = "";
        input.text = "";
        index = 0;
        pending = null;
        open = true;
        input.forceActiveFocus();
    }

    function close() {
        open = false;
    }

    function move(delta) {
        if (results.length === 0)
            return;
        const next = index + delta;
        if (next >= 0 && next < results.length)
            index = next;
        else if (Math.abs(delta) > 1 && delta > 0)
            index = results.length - 1;
    }

    // Hyprland hands the keyboard back to the window once this panel is gone,
    // so the typing waits for that.
    function take(item, type) {
        if (!item)
            return;
        const next = [item.emoji].concat(recent.filter(e => e !== item.emoji)).slice(0, 36);
        recent = next;
        store.setText(JSON.stringify(next));
        pending = () => Quickshell.execDetached(["sh", "-c", type ? "sleep 0.1; wtype \"$1\"; wl-copy \"$1\"" : "wl-copy \"$1\"", "emoji", item.emoji]);
        close();
    }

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
    WlrLayershell.namespace: "quickshell:emoji"
    WlrLayershell.keyboardFocus: open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    IpcHandler {
        target: "emoji"

        function toggle(): void {
            root.open ? root.close() : root.show();
        }
    }

    Connections {
        target: Desk

        function onEmojiRequested() {
            root.show();
        }
    }

    Process {
        running: true
        command: ["sh", "-c", "sed '1,/^### DATA ###$/d' ~/.local/bin/smiley-menu"]
        stdout: StdioCollector {
            onStreamFinished: root.all = root.parse(text)
        }
    }

    FileView {
        id: store
        path: Quickshell.statePath("emoji.json")
        printErrors: false
        onLoaded: {
            try {
                root.recent = JSON.parse(text());
            } catch (e) {}
        }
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
        width: 16 + root.columns * 60
        height: 62 + 9 + 6 * 60 + 9 + 84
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
            text: String.fromCodePoint(0xF0349)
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
                    root.move(root.columns);
                else if (event.key === Qt.Key_Up || (ctrl && (event.key === Qt.Key_K || event.key === Qt.Key_P)))
                    root.move(-root.columns);
                else if (event.key === Qt.Key_Right || event.key === Qt.Key_Tab)
                    root.move(1);
                else if (event.key === Qt.Key_Left || event.key === Qt.Key_Backtab)
                    root.move(-1);
                else if (event.key === Qt.Key_PageDown)
                    root.move(root.columns * 5);
                else if (event.key === Qt.Key_PageUp)
                    root.move(-root.columns * 5);
                else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter)
                    root.take(root.current, !(event.modifiers & Qt.ShiftModifier));
                else
                    event.accepted = false;
            }

            Text {
                visible: input.text === ""
                anchors.verticalCenter: parent.verticalCenter
                text: "Search emoji"
                color: Theme.dim
                opacity: 0.6
                font: input.font
            }
        }

        Text {
            anchors.right: parent.right
            anchors.rightMargin: 22
            anchors.verticalCenter: input.verticalCenter
            text: root.query.trim() === "" ? (root.recent.length ? "recent first" : "") : root.results.length + " found"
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

        // ---- the grid ----
        GridView {
            id: grid

            x: 8
            y: 71
            width: root.columns * 60
            height: 6 * 60
            cellWidth: 60
            cellHeight: 60
            clip: true
            model: root.results
            currentIndex: root.index
            boundsBehavior: Flickable.StopAtBounds
            highlightMoveDuration: 90
            highlight: Rectangle {
                radius: Style.radiusMid
                color: Qt.rgba(Theme.border.r, Theme.border.g, Theme.border.b, 0.32)
                border.color: Theme.border
                border.width: 1
            }

            delegate: Item {
                id: cell

                required property var modelData
                required property int index

                width: grid.cellWidth
                height: grid.cellHeight

                Text {
                    anchors.centerIn: parent
                    text: cell.modelData.emoji
                    font.family: "Noto Color Emoji"
                    font.pixelSize: 30
                    scale: cell.index === root.index ? 1.18 : 1
                    Behavior on scale { NumberAnimation { duration: 110; easing.type: Easing.OutCubic } }
                }

                MouseArea {
                    anchors.fill: parent
                    hoverEnabled: true
                    onPositionChanged: {
                        if (root.index !== cell.index)
                            root.index = cell.index;
                    }
                    onClicked: root.take(cell.modelData, true)
                }
            }
        }

        Text {
            visible: root.open && root.results.length === 0 && root.all.length > 0
            anchors.centerIn: grid
            text: "nothing matches"
            color: Theme.dim
            font.family: Theme.font
            font.pixelSize: Theme.fontSize - 2
        }

        Rectangle {
            y: grid.y + grid.height + 8
            width: parent.width
            height: 1
            color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.12)
        }

        // ---- the selected one ----
        Item {
            x: 22
            y: grid.y + grid.height + 9
            width: parent.width - 44
            height: 84

            Text {
                id: big
                anchors.verticalCenter: parent.verticalCenter
                text: root.current?.emoji ?? ""
                font.family: "Noto Color Emoji"
                font.pixelSize: 48
            }

            Column {
                anchors.left: big.right
                anchors.leftMargin: 18
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                spacing: 6

                Text {
                    width: parent.width
                    text: root.current?.name ?? ""
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    color: Theme.text
                    font.family: Theme.font
                    font.pixelSize: Theme.fontSize
                }

                Text {
                    width: parent.width
                    text: root.current ? "enter  type it     shift+enter  copy only     arrows  move" : ""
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
