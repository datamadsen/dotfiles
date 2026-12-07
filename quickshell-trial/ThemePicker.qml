import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

// Theme gallery: every farv theme as a small desktop drawn in its own colours
// on its own wallpaper, with the selected theme's wallpapers underneath.
// Arrows move, typing filters, Enter applies and closes, Escape closes.
// A click applies and leaves the gallery open, so themes can be tried in turn.
PanelWindow {
    id: root

    property bool open: false
    property var themes: []
    property string background: ""   // file name of the current wallpaper
    property string filter: ""
    property int index: 0
    property bool inStrip: false     // keyboard is on the wallpaper strip
    property int stripIndex: 0
    property bool pointerSeen: false
    property point pointerAt: Qt.point(0, 0)
    property bool startOnCurrent: false   // opening: select the theme in use

    readonly property int cols: 6
    readonly property int cardWidth: 176
    readonly property int cardHeight: 110
    readonly property int gap: 14
    readonly property int pad: 24
    readonly property var shown: themes.filter(t => t.name.includes(filter.trim().toLowerCase()))
    readonly property var current: shown[index] ?? null
    // dark and light sections; items are positions in "shown"
    readonly property var sections: ["dark", "light"].map(category => ({
        title: category,
        items: shown.map((t, at) => at).filter(at => shown[at].category === category)
    })).filter(section => section.items.length > 0)
    // the rows as drawn, for moving up and down across sections
    readonly property var rows: {
        const all = [];
        for (const section of sections) {
            for (let i = 0; i < section.items.length; i += cols)
                all.push(section.items.slice(i, i + cols));
        }
        return all;
    }

    function show() {
        filter = "";
        input.text = "";
        inStrip = false;
        stripIndex = 0;
        startOnCurrent = true;
        pointerSeen = false;
        loader.running = true;
        Style.refresh();
        open = true;
        input.forceActiveFocus();
    }

    function close() {
        open = false;
    }

    function apply(theme, wallpaper) {
        if (!theme)
            return;
        let command = "farv use " + theme.name;
        if (wallpaper)
            command += " && farv background set '" + wallpaper.split("/").pop().replace(/'/g, "'\\''") + "'";
        Quickshell.execDetached(["sh", "-c", command]);
        refresh.restart();
    }

    function move(dx, dy) {
        if (inStrip) {
            if (dy < 0)
                inStrip = false;
            else if (dx !== 0)
                stripIndex = Math.max(0, Math.min((current?.backgrounds.length ?? 1) - 1, stripIndex + dx));
            return;
        }
        let next = index + dx;
        if (dy !== 0) {
            const row = rows.findIndex(r => r.includes(index));
            const target = rows[row + dy];
            next = target ? target[Math.min(rows[row].indexOf(index), target.length - 1)] : -1;
        }
        if (next >= 0 && next < shown.length) {
            index = next;
            stripIndex = 0;
        } else if (dy > 0 && current && current.backgrounds.length) {
            inStrip = true;
        }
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
    WlrLayershell.namespace: "quickshell:themes"
    WlrLayershell.keyboardFocus: open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    IpcHandler {
        target: "themes"

        function toggle(): void {
            root.open ? root.close() : root.show();
        }
    }

    Connections {
        target: Desk

        function onThemePickerRequested() {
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
                    const selected = root.startOnCurrent ? "" : root.current?.name;
                    root.startOnCurrent = false;
                    root.themes = data.themes;
                    root.background = data.background;
                    // keep the selection where it was, or start on the current theme
                    const at = root.shown.findIndex(t => selected ? t.name === selected : t.current);
                    root.index = Math.max(0, at);
                } catch (e) {
                    console.error("could not read the theme list:", e);
                }
            }
        }
    }

    // after applying: farv needs a moment before "current" has moved
    Timer {
        id: refresh
        interval: 1200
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

    Rectangle {
        id: box

        anchors.centerIn: parent
        width: root.cols * root.cardWidth + (root.cols - 1) * root.gap + 2 * root.pad
        height: 62 + root.pad + grid.height + 20 + strip.height + root.pad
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
            text: String.fromCodePoint(0xF03D8)
            color: Theme.dim
            font.family: Theme.font
            font.pixelSize: 22
        }

        TextInput {
            id: input

            x: root.pad + 38
            width: parent.width - 2 * root.pad - 38 - (styles.visible ? styles.width + 16 : 0)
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
                root.inStrip = false;
            }

            Keys.onPressed: event => {
                event.accepted = true;
                if (event.key === Qt.Key_Escape)
                    root.close();
                else if ((event.modifiers & Qt.ControlModifier) && event.key === Qt.Key_S)
                    Style.next();
                else if (event.key === Qt.Key_Right)
                    root.move(1, 0);
                else if (event.key === Qt.Key_Left)
                    root.move(-1, 0);
                else if (event.key === Qt.Key_Down || event.key === Qt.Key_Tab)
                    root.move(0, 1);
                else if (event.key === Qt.Key_Up || event.key === Qt.Key_Backtab)
                    root.move(0, -1);
                else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                    root.apply(root.current, root.inStrip ? root.current.backgrounds[root.stripIndex] : "");
                    root.close();
                } else
                    event.accepted = false;
            }

            Text {
                visible: input.text === ""
                anchors.verticalCenter: parent.verticalCenter
                text: "Theme"
                color: Theme.dim
                opacity: 0.6
                font: input.font
            }
        }

        // ---- the shape of things: farv's styles, beside its themes ----
        Row {
            id: styles

            visible: Style.available.length > 1
            anchors.right: parent.right
            anchors.rightMargin: root.pad
            anchors.verticalCenter: input.verticalCenter
            spacing: 6

            Text {
                anchors.verticalCenter: parent.verticalCenter
                rightPadding: 8
                text: "style  ctrl+s"
                color: Theme.dim
                opacity: 0.7
                font.family: Theme.font
                font.pixelSize: Theme.fontSize - 5
            }

            Repeater {
                model: Style.available

                Rectangle {
                    id: chip

                    required property string modelData
                    readonly property bool on: modelData === Style.name

                    width: chipLabel.implicitWidth + 24
                    height: 28
                    radius: Style.pill(height)
                    color: on ? Qt.rgba(Theme.border.r, Theme.border.g, Theme.border.b, 0.6)
                              : Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, chipArea.containsMouse ? 0.14 : 0.07)
                    Behavior on color { ColorAnimation { duration: 140 } }

                    Text {
                        id: chipLabel
                        anchors.centerIn: parent
                        text: chip.modelData
                        color: Theme.text
                        opacity: chip.on ? 1 : 0.7
                        font.family: Theme.font
                        font.pixelSize: Theme.fontSize - 3
                    }

                    MouseArea {
                        id: chipArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: Style.use(chip.modelData)
                    }
                }
            }
        }

        Rectangle {
            y: 62
            width: parent.width
            height: 1
            color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.12)
        }

        // ---- themes ----
        Column {
            id: grid

            x: root.pad
            y: 62 + root.pad - 6
            spacing: 10

            Repeater {
                model: root.sections

                Column {
                    id: section

                    required property var modelData
                    spacing: 8

                    Text {
                        text: section.modelData.title
                        color: Theme.dim
                        font.family: Theme.font
                        font.pixelSize: Theme.fontSize - 4
                    }

                    Grid {
                        columns: root.cols
                        columnSpacing: root.gap
                        rowSpacing: 6

                        Repeater {
                            model: section.modelData.items

                Item {
                    id: card

                    required property int modelData   // position in root.shown
                    readonly property int at: modelData
                    readonly property var theme: root.shown[at] ?? ({ name: "", category: "", current: false, colors: {}, backgrounds: [] })
                    readonly property var colors: theme.colors
                    readonly property bool selected: at === root.index
                    // the wallpaper in use for the current theme, otherwise the theme's first
                    readonly property string wallpaper: {
                        const all = theme.backgrounds;
                        if (theme.current)
                            return all.find(f => f.endsWith("/" + root.background)) ?? all[0] ?? "";
                        return all[0] ?? "";
                    }

                    width: root.cardWidth
                    height: root.cardHeight + 30

                    // each card sits a little above the panel, the selected one higher
                    Shadow {
                        anchors.fill: desk
                        depth: card.selected ? 1.4 : 0.5
                        radius: Style.radiusMid
                    }

                    // a small desktop in the theme's own colours
                    Rectangle {
                        id: desk

                        width: parent.width
                        height: root.cardHeight
                        radius: Style.radiusMid
                        color: card.colors.surface ?? card.colors.base ?? Theme.base

                        Clip {
                            anchors.fill: parent
                            radius: desk.radius

                            Image {
                                anchors.fill: parent
                                source: card.wallpaper ? "file://" + card.wallpaper : ""
                                sourceSize.width: 352
                                sourceSize.height: 220
                                fillMode: Image.PreserveAspectCrop
                                asynchronous: true
                            }

                            Rectangle {   // bar: a strip, or the first island of a floating one
                                x: Style.floatingBar ? 5 : 0
                                y: Style.floatingBar ? 4 : 0
                                width: Style.floatingBar ? marks.width + 10 : parent.width
                                height: 9
                                radius: Style.floatingBar ? height / 2 : 0
                                color: card.colors.base ?? Theme.base

                                Row {
                                    id: marks
                                    x: 5
                                    anchors.verticalCenter: parent.verticalCenter
                                    spacing: 3

                                    Repeater {
                                        model: 4

                                        Rectangle {
                                            width: 5
                                            height: 3
                                            color: card.colors.text ?? Theme.text
                                            opacity: index === 0 ? 1 : 0.45
                                        }
                                    }
                                }
                            }

                            Rectangle {   // a window
                                x: 20
                                y: 26
                                width: parent.width - 40
                                height: parent.height - 42
                                radius: Style.soft ? 5 : 0
                                color: card.colors.base ?? Theme.base
                                border.color: card.colors.border ?? Theme.border
                                border.width: 1

                                Column {
                                    x: 10
                                    y: 10
                                    spacing: 6

                                    Rectangle { width: 74; height: 4; color: card.colors.text ?? Theme.text }
                                    Rectangle { width: 104; height: 4; color: card.colors.muted ?? Theme.dim }
                                    Rectangle { width: 52; height: 4; color: card.colors.border ?? Theme.border }
                                    Rectangle { width: 88; height: 4; color: card.colors.text ?? Theme.text; opacity: 0.7 }
                                }
                            }
                        }
                    }

                    Rectangle {
                        anchors.fill: desk
                        anchors.margins: -4
                        radius: Style.soft ? desk.radius + 4 : 0
                        color: "transparent"
                        border.color: Theme.text   // some themes have a border colour too pale to see
                        border.width: 2
                        opacity: card.selected ? 1 : 0
                        Behavior on opacity { NumberAnimation { duration: 110 } }
                    }

                    Text {
                        anchors.top: desk.bottom
                        anchors.topMargin: 7
                        width: parent.width - mark.width - 6
                        text: card.theme.name
                        textFormat: Text.PlainText
                        elide: Text.ElideRight
                        color: card.selected || card.theme.current ? Theme.text : Theme.dim
                        font.family: Theme.font
                        font.pixelSize: Theme.fontSize - 3
                    }

                    Text {
                        id: mark
                        anchors.top: desk.bottom
                        anchors.topMargin: 7
                        anchors.right: parent.right
                        text: card.theme.current ? "current" : ""
                        color: card.theme.current ? Theme.text : Theme.dim
                        opacity: card.theme.current ? 1 : 0.6
                        font.family: Theme.font
                        font.pixelSize: Theme.fontSize - 5
                    }

                    MouseArea {
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onPositionChanged: mouse => {
                            // a pointer that merely rests here must not steal the selection
                            const p = mapToItem(box, mouse.x, mouse.y);
                            const moved = root.pointerSeen && (Math.abs(p.x - root.pointerAt.x) > 1 || Math.abs(p.y - root.pointerAt.y) > 1);
                            root.pointerAt = p;
                            root.pointerSeen = true;
                            if (moved && root.index !== card.at) {
                                root.index = card.at;
                                root.inStrip = false;
                                root.stripIndex = 0;
                            }
                        }
                        onClicked: root.apply(card.theme, "")
                    }
                }
                        }
                    }
                }
            }
        }

        Text {
            visible: root.open && root.shown.length === 0
            anchors.centerIn: grid
            text: root.themes.length === 0 ? "loading themes" : "no theme matches"
            color: Theme.dim
            font.family: Theme.font
            font.pixelSize: Theme.fontSize - 2
        }

        // ---- wallpapers of the selected theme ----
        Item {
            id: strip

            x: root.pad
            y: grid.y + grid.height + 20
            width: parent.width - 2 * root.pad
            height: 112

            Text {
                id: stripTitle
                text: root.current
                    ? (root.current.backgrounds.length ? root.current.name + " wallpapers" : root.current.name + " has no wallpapers of its own")
                    : ""
                color: Theme.dim
                font.family: Theme.font
                font.pixelSize: Theme.fontSize - 4
            }

            ListView {
                id: papers

                y: 24
                width: parent.width
                height: 84
                orientation: ListView.Horizontal
                spacing: 10
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                model: root.current?.backgrounds ?? []
                currentIndex: root.inStrip ? root.stripIndex : -1
                highlightMoveDuration: 120

                delegate: Item {
                    id: paper

                    required property string modelData
                    required property int index
                    readonly property bool inUse: root.current?.current && modelData.endsWith("/" + root.background)
                    readonly property bool selected: root.inStrip && index === root.stripIndex

                    width: 128
                    height: 84

                    Clip {
                        x: 2
                        y: 2
                        width: 124
                        height: 78
                        radius: Style.radiusSmall

                        Image {
                            anchors.fill: parent
                            source: "file://" + paper.modelData
                            sourceSize.width: 248
                            sourceSize.height: 156
                            fillMode: Image.PreserveAspectCrop
                            asynchronous: true
                        }
                    }

                    Rectangle {
                        anchors.fill: parent
                        radius: Style.soft ? Style.radiusSmall + 2 : 0
                        color: "transparent"
                        border.color: Theme.text
                        border.width: 2
                        opacity: paper.selected || paperArea.containsMouse ? 1 : paper.inUse ? 0.45 : 0
                        Behavior on opacity { NumberAnimation { duration: 110 } }
                    }

                    MouseArea {
                        id: paperArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.apply(root.current, paper.modelData)
                    }
                }
            }
        }
    }
}
