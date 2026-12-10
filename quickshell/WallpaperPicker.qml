import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

// Wallpaper chooser: the wallpapers of every farv theme, the theme in use
// first. Arrows move, typing filters (a theme's name, "dark", "light", or part
// of a file name), Enter sets the wallpaper and closes, Escape closes. A click
// sets it and leaves the chooser open, so several can be tried.
// A wallpaper of another theme joins the theme in use (see wallpaper.sh).
// Ctrl+P pins the wallpaper on the desktop, so that it stays when the theme
// changes; setting another one moves the pin (see pinned-wallpaper.sh).
PanelWindow {
    id: root

    property bool open: false
    property var themes: []
    property string background: ""   // file name of the wallpaper in use
    property var thumbs: ({})        // wallpaper -> its small copy, where there is one
    property var pinned: []          // the listed pictures that are the pinned one
    property string filter: ""
    property int index: 0            // position in "papers"
    property bool startOnCurrent: false

    readonly property int cols: 6
    readonly property int cardWidth: 176
    readonly property int cardHeight: 110
    readonly property int gap: 14
    readonly property int pad: 24
    readonly property var currentTheme: themes.find(t => t.current) ?? null

    // the theme in use first, then the others as the gallery has them
    readonly property var ordered: themes.filter(t => t.current).concat(themes.filter(t => !t.current))
    // every wallpaper that passes the filter: { path, name, theme }
    readonly property var papers: {
        const words = filter.trim().toLowerCase().split(/\s+/).filter(w => w !== "");
        const list = [];
        for (const t of ordered) {
            for (const path of t.backgrounds) {
                const name = path.split("/").pop();
                const text = (t.name + " " + t.category + " " + name).toLowerCase();
                if (words.every(w => text.includes(w)))
                    list.push({ path: path, name: name, theme: t });
            }
        }
        return list;
    }
    // what the list shows: a heading per theme, then its wallpapers in rows
    readonly property var rows: {
        const all = [];
        let at = 0;
        while (at < papers.length) {
            const theme = papers[at].theme;
            let end = at;
            while (end < papers.length && papers[end].theme === theme)
                end++;
            all.push({ theme: theme, count: end - at, items: [] });
            for (let i = at; i < end; i += cols)
                all.push({ theme: null, count: 0, items: Array.from({ length: Math.min(cols, end - i) }, (_, k) => i + k) });
            at = end;
        }
        return all;
    }
    readonly property var selected: papers[index] ?? null

    function inUse(paper) {
        // a pinned one may be of another theme, and is then not among this theme's
        return pinned.includes(paper.path) || (paper.theme.current && paper.name === background);
    }

    function togglePin() {
        Quickshell.execDetached([Quickshell.shellPath("pinned-wallpaper.sh"), "toggle"]);
        pinRefresh.restart();
    }

    function show() {
        filter = "";
        input.text = "";
        startOnCurrent = true;
        loader.running = true;
        thumber.running = true;
        open = true;
        input.forceActiveFocus();
    }

    function close() {
        open = false;
    }

    function apply(paper) {
        if (!paper || !currentTheme)
            return;
        Quickshell.execDetached([Quickshell.shellPath("wallpaper.sh"), paper.path, currentTheme.category, currentTheme.name]);
        refresh.restart();
    }

    function rowOf(at) {
        return rows.findIndex(r => r.items.includes(at));
    }

    function move(dx, dy) {
        let next = index + dx;
        if (dy !== 0) {
            const row = rowOf(index);
            let to = row + dy;
            while (rows[to] && rows[to].items.length === 0)   // over the headings
                to += dy;
            next = rows[to] ? rows[to].items[Math.min(rows[row].items.indexOf(index), rows[to].items.length - 1)] : -1;
        }
        if (next >= 0 && next < papers.length)
            index = next;
    }

    onIndexChanged: reveal()
    function reveal() {
        const row = rowOf(index);
        if (row < 0)
            return;
        // with its heading, when it is the first row under one
        const first = row > 0 && rows[row - 1].items.length === 0 ? row - 1 : row;
        slide.stop();
        list.positionViewAtIndex(first, ListView.Contain);
        list.positionViewAtIndex(row, ListView.Contain);
    }

    screen: Desk.screen
    visible: open || backdrop.opacity > 0
    color: "transparent"
    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "quickshell:wallpapers"
    WlrLayershell.keyboardFocus: open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    IpcHandler {
        target: "wallpapers"

        function toggle(): void {
            root.open ? root.close() : root.show();
        }
    }

    Connections {
        target: Desk

        function onWallpaperPickerRequested() {
            root.show();
        }
    }

    Process {
        id: loader
        command: [Quickshell.shellPath("themes.py")]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const data = JSON.parse(text);
                    const kept = root.startOnCurrent ? "" : root.selected?.path ?? "";
                    root.startOnCurrent = false;
                    root.themes = data.themes;
                    root.background = data.background;
                    root.thumbs = data.thumbs ?? {};
                    root.pinned = data.pinned ?? [];
                    // stay on the same picture, or start on the one in use
                    const at = root.papers.findIndex(p => kept ? p.path === kept : root.inUse(p));
                    root.index = Math.max(0, at);
                    root.reveal();
                } catch (e) {
                    console.error("could not read the wallpaper list:", e);
                }
            }
        }
    }

    // The pictures are far larger than they are shown, and two hundred of
    // them are slow to scroll through, so small copies are kept (themes.py).
    // New ones are made when the chooser opens, and shown when they are done.
    Process {
        id: thumber
        command: [Quickshell.shellPath("themes.py"), "thumbs"]
        stdout: StdioCollector {
            onStreamFinished: {
                if (Number(text.trim()) > 0 && root.open)
                    loader.running = true;
            }
        }
    }

    // after setting one: farv needs a moment before "current" has moved
    Timer {
        id: refresh
        interval: 1200
        onTriggered: loader.running = true
    }

    // after pinning: nothing to wait for but the link itself
    Timer {
        id: pinRefresh
        interval: 150
        onTriggered: loader.running = true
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

    Box {
        id: box

        anchors.centerIn: parent
        width: root.cols * root.cardWidth + (root.cols - 1) * root.gap + 2 * root.pad
        height: Math.min(parent.height - 120, 62 + 4 * (root.cardHeight + root.gap) + 3 * 40 + 46)
        radius: Style.radiusLarge
        color: Style.surface
        border.color: Style.outline
        border.width: 1
        opacity: root.open ? 1 : 0
        scale: root.open ? 1 : 0.97
        Behavior on opacity { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
        Behavior on scale { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
        Behavior on color { ColorAnimation { duration: 300 } }

        Shadow {
            depth: 3
        }

        MouseArea {
            anchors.fill: parent   // clicks inside the box do not close it
        }

        // ---- filter ----
        Text {
            x: root.pad
            anchors.verticalCenter: input.verticalCenter
            text: String.fromCodePoint(0xF02E9)
            color: Theme.dim
            font.family: Theme.font
            font.pixelSize: 22
        }

        TextInput {
            id: input

            x: root.pad + 38
            width: parent.width - 2 * root.pad - 38 - count.width - 16
            height: 62
            verticalAlignment: TextInput.AlignVCenter
            focus: true
            clip: true
            color: Theme.text
            selectionColor: Theme.border
            font.family: Theme.font
            font.pixelSize: 20
            onTextEdited: {
                root.filter = text;
                root.index = 0;
                list.positionViewAtBeginning();
            }

            Keys.onPressed: event => {
                event.accepted = true;
                if (event.key === Qt.Key_Escape)
                    root.close();
                else if (event.key === Qt.Key_Right)
                    root.move(1, 0);
                else if (event.key === Qt.Key_Left)
                    root.move(-1, 0);
                else if (event.key === Qt.Key_Down || event.key === Qt.Key_Tab)
                    root.move(0, 1);
                else if (event.key === Qt.Key_Up || event.key === Qt.Key_Backtab)
                    root.move(0, -1);
                else if (event.key === Qt.Key_PageDown)
                    for (let i = 0; i < 3; i++) root.move(0, 1);
                else if (event.key === Qt.Key_PageUp)
                    for (let i = 0; i < 3; i++) root.move(0, -1);
                else if (event.key === Qt.Key_P && (event.modifiers & Qt.ControlModifier))
                    root.togglePin();
                else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                    root.apply(root.selected);
                    root.close();
                } else
                    event.accepted = false;
            }

            Text {
                visible: input.text === ""
                anchors.verticalCenter: parent.verticalCenter
                text: "Wallpaper: a theme, dark, light or a name"
                color: Theme.dim
                opacity: 0.6
                font: input.font
            }
        }

        Text {
            id: count
            anchors.right: parent.right
            anchors.rightMargin: root.pad
            anchors.verticalCenter: input.verticalCenter
            text: root.papers.length + (root.papers.length === 1 ? " wallpaper" : " wallpapers")
            color: Theme.dim
            font.family: Theme.font
            font.pixelSize: Theme.fontSize - 3
        }

        Rectangle {
            x: 0
            y: 62
            width: parent.width
            height: 1
            color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.1)
        }

        // ---- the wallpapers, theme by theme ----
        ListView {
            id: list

            x: root.pad
            y: 63
            width: parent.width - 2 * root.pad
            height: parent.height - 63 - 46
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            // rows stay alive well outside the view: a picture is cut down from
            // its full size only once, not each time it scrolls back in
            cacheBuffer: 1200
            // the wheel is ours (below): the view's own takes small steps and
            // then drags to a halt
            interactive: false
            model: root.rows

            property real goal: 0   // where a turn of the wheel is heading

            function scrollBy(distance, glide) {
                const top = originY, bottom = Math.max(originY, originY + contentHeight - height);
                const from = slide.running ? goal : contentY;
                goal = Math.max(top, Math.min(bottom, from + distance));
                slide.stop();
                if (glide) {
                    slide.to = goal;
                    slide.start();
                } else {
                    contentY = goal;
                }
            }

            NumberAnimation {
                id: slide
                target: list
                property: "contentY"
                duration: 160
                easing.type: Easing.OutCubic
            }

            MouseArea {
                parent: list       // over the view, not inside what scrolls
                anchors.fill: parent
                z: 1
                acceptedButtons: Qt.NoButton
                // A touchpad or a trackball says how far in pixels, a wheel how
                // many notches. Hyprland hands the touchpad's on at well under
                // half (input.touchpad.scroll_factor), which suits a page of
                // text and is far too little for a wall of pictures: so it is
                // multiplied up here, and more the faster the fingers go.
                onWheel: wheel => {
                    const d = wheel.pixelDelta.y;
                    if (d !== 0)
                        list.scrollBy(-d * (4 + Math.min(6, Math.abs(d) / 6)), false);
                    else
                        list.scrollBy(-wheel.angleDelta.y / 120 * 2 * (root.cardHeight + root.gap), true);
                }
            }

            delegate: Item {
                id: row

                required property var modelData
                readonly property bool heading: modelData.items.length === 0

                width: list.width
                height: heading ? 40 : root.cardHeight + root.gap

                // a heading: the theme's colours, its name, how many
                Row {
                    visible: row.heading
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: 10
                    spacing: 8

                    Row {
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 3

                        Repeater {
                            model: row.heading ? ["base", "border", "text"].map(k => row.modelData.theme.colors[k]).filter(c => c) : []

                            Rectangle {
                                required property string modelData
                                width: 9
                                height: 9
                                radius: Style.soft ? 5 : 0
                                color: modelData
                                border.color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.25)
                                border.width: 1
                            }
                        }
                    }

                    Text {
                        text: row.heading ? row.modelData.theme.name : ""
                        color: Theme.text
                        opacity: 0.9
                        font.family: Theme.font
                        font.pixelSize: Theme.fontSize - 3
                    }

                    Text {
                        text: row.heading ? (row.modelData.theme.current ? "the theme in use · " : "") + row.modelData.count : ""
                        color: Theme.dim
                        font.family: Theme.font
                        font.pixelSize: Theme.fontSize - 3
                    }
                }

                Row {
                    visible: !row.heading
                    spacing: root.gap

                    Repeater {
                        model: row.modelData.items

                        Item {
                            id: card

                            required property int modelData   // position in "papers"
                            readonly property var paper: root.papers[modelData] ?? null
                            readonly property bool chosen: root.index === modelData
                            readonly property bool used: paper !== null && root.inUse(paper)

                            width: root.cardWidth
                            height: root.cardHeight

                            Clip {
                                x: 3
                                y: 3
                                width: parent.width - 6
                                height: parent.height - 6
                                radius: Style.radiusSmall

                                Rectangle {
                                    anchors.fill: parent
                                    color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.06)
                                }

                                Image {
                                    anchors.fill: parent
                                    // the small copy; until there is one, the picture itself
                                    source: card.paper ? "file://" + (root.thumbs[card.paper.path] ?? card.paper.path) : ""
                                    sourceSize.width: 352
                                    sourceSize.height: 220
                                    fillMode: Image.PreserveAspectCrop
                                    asynchronous: true
                                    opacity: status === Image.Ready ? 1 : 0
                                    Behavior on opacity { NumberAnimation { duration: 160 } }
                                }

                                // the one on the desktop now
                                Box {
                                    visible: card.used
                                    x: 6
                                    y: 6
                                    width: usedText.implicitWidth + 14
                                    height: 20
                                    radius: Style.pill(height)
                                    color: Theme.border

                                    Text {
                                        id: usedText
                                        anchors.centerIn: parent
                                        text: card.paper && root.pinned.includes(card.paper.path) ? "pinned" : "in use"
                                        color: Theme.base
                                        font.family: Theme.font
                                        font.pixelSize: Theme.fontSize - 5
                                    }
                                }
                            }

                            Box {
                                anchors.fill: parent
                                radius: Style.soft ? Style.radiusSmall + 3 : 0
                                color: "transparent"
                                border.color: card.chosen ? Theme.border : Theme.text
                                border.width: card.chosen ? 3 : 2
                                opacity: card.chosen ? 1 : cardArea.containsMouse ? 0.6 : 0
                                Behavior on opacity { NumberAnimation { duration: 110 } }
                            }

                            MouseArea {
                                id: cardArea
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    root.index = card.modelData;
                                    root.apply(card.paper);
                                }
                            }
                        }
                    }
                }
            }
        }

        Text {
            visible: root.open && root.papers.length === 0
            anchors.centerIn: list
            text: root.themes.length === 0 ? "loading wallpapers" : "no wallpaper matches"
            color: Theme.dim
            font.family: Theme.font
            font.pixelSize: Theme.fontSize - 2
        }

        // ---- the selected one, and what Enter would do ----
        Rectangle {
            x: 0
            y: parent.height - 46
            width: parent.width
            height: 1
            color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.1)
        }

        Text {
            x: root.pad
            y: parent.height - 45
            width: parent.width - 2 * root.pad - note.width - 16
            height: 45
            verticalAlignment: Text.AlignVCenter
            text: root.selected ? root.selected.name : ""
            textFormat: Text.PlainText
            elide: Text.ElideMiddle
            color: Theme.text
            opacity: 0.85
            font.family: Theme.font
            font.pixelSize: Theme.fontSize - 3
        }

        Text {
            id: note
            anchors.right: parent.right
            anchors.rightMargin: root.pad
            y: parent.height - 45
            height: 45
            verticalAlignment: Text.AlignVCenter
            text: (!root.selected ? ""
                : root.inUse(root.selected) ? "on the desktop now"
                : root.pinned.length ? "Enter sets and pins it"
                : root.selected.theme.current ? "Enter sets it"
                : "Enter sets it · it joins " + (root.currentTheme?.name ?? "this theme") + "'s wallpapers")
                + (root.pinned.length ? " · pinned, Ctrl+P unpins" : " · Ctrl+P pins the one on the desktop")
            color: Theme.dim
            font.family: Theme.font
            font.pixelSize: Theme.fontSize - 3
        }
    }
}
