import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

// The app store: every package of the pacman repositories and the AUR, and
// among them the desktop apps with their icons, screenshots and categories,
// the ones most Arch users have first. store.py keeps the catalogue; this
// shows it.
//
// Typing searches: everything under "All", or within the category. Up and
// Down move through the list, Tab and Shift+Tab through the categories.
// Enter installs the selected package in a terminal (yay asks before it
// changes anything), Ctrl+D removes it. Ctrl+O, S, I and B open its website,
// source, package page and build recipe in the browser, Ctrl+Y a YouTube
// search for it. Shift+Left/Right turn its pictures, Shift+Up/Down scroll
// what is written about it, Ctrl+R fetches the catalogue anew.
PanelWindow {
    id: root

    property bool open: false
    property string query: ""
    property string cat: "all"
    property var cats: []              // [{ key, label, count }]
    property var rows: []              // the packages listed (see "present" in store.py)
    property var status: ({ building: true })
    property int index: 0
    property int serial: 0             // numbers the lists asked for: a late answer is dropped
    property bool waiting: false       // a list has been asked for and is not here yet
    property bool keep: false          // the list coming is the same one again: stay on the package
    property string stage: ""          // what the catalogue's update is doing, "" when it is not
    property var shots: []             // the selected package's pictures that have arrived: [{ n, path, card }]
    property bool shotsDone: false
    property int shot: 0

    readonly property int pad: 22
    readonly property int rowHeight: 56
    readonly property color warn: Theme.dark ? "#e5b567" : "#9a5b00"
    readonly property var selected: rows[index] ?? null
    readonly property string selectedName: selected?.name ?? ""
    // nothing to browse without Arch's app catalogue: the list offers to install it
    readonly property bool bare: !status.building && !status.catalogue && cat === "all" && query.trim() === ""
    readonly property var keys: ({ Website: "O", Source: "S", Package: "I", PKGBUILD: "B", Videos: "Y" })
    readonly property var links: {
        const p = selected;
        if (!p)
            return [];
        const words = p.title + (p.title.toLowerCase().includes(p.name.toLowerCase()) ? "" : " " + p.name) + " linux";
        return p.links.concat([["Videos", "https://www.youtube.com/results?search_query=" + encodeURIComponent(words), words]]);
    }

    function show() {
        open = true;
        input.forceActiveFocus();
        input.selectAll();   // what was searched for last is still there: typing replaces it
        keep = true;
        ask();
        if (!refresher.running)
            refresher.exec([Quickshell.shellPath("store.py"), "refresh"]);
    }

    function close() {
        open = false;
    }

    function ask() {
        serial += 1;
        waiting = true;
        lister.exec([Quickshell.shellPath("store.py"), "list", "--cat=" + cat, "--query=" + query, "--tag=" + serial]);
    }

    function listed(text) {
        let data;
        try {
            data = JSON.parse(text);
        } catch (e) {
            return;   // one that was cut short by the next
        }
        if (data.tag !== String(serial))
            return;
        const name = keep ? selectedName : "";
        keep = false;
        waiting = false;
        rows = data.rows;
        status = data.status;
        if (data.cats.length)
            cats = data.cats;
        index = Math.max(0, name === "" ? 0 : rows.findIndex(r => r.name === name));
    }

    function search(text) {
        query = text;
        index = 0;
        typing.restart();
    }

    function choose(key) {
        if (key === cat)
            return;
        cat = key;
        index = 0;
        ask();
    }

    function step(by) {
        const at = cats.findIndex(c => c.key === cat);
        if (cats.length)
            choose(cats[(Math.max(0, at) + by + cats.length) % cats.length].key);
    }

    function move(by) {
        if (rows.length)
            index = Math.max(0, Math.min(rows.length - 1, index + by));
    }

    function turn(by) {
        if (shots.length > 1)
            shot = (shot + by + shots.length) % shots.length;
    }

    // yay in a small terminal of its own; the store steps aside for it
    function terminal(action, name) {
        Quickshell.execDetached(["ghostty", "--class=TUI.float.info", "-e", Quickshell.shellPath("store.sh"), action, name]);
        close();
    }

    function install() {
        if (bare && rows.length === 0)
            terminal("install", status.cataloguePackage);
        else if (selected && !selected.installed)
            terminal("install", selected.name);
    }

    function remove() {
        if (selected?.installed)
            terminal("remove", selected.name);
    }

    function follow(label) {
        const link = links.find(l => l[0] === label) ?? (label === "Website" ? links.find(l => l[0] === "Source") : null);
        if (!link)
            return;
        close();
        Desk.openLink(link[1]);
    }

    function update() {
        refresher.exec([Quickshell.shellPath("store.py"), "refresh", "--force"]);
    }

    // ---- how things are worded ----

    function amount(n) {
        return n >= 10000 ? Math.round(n / 1000) + "k" : n >= 1000 ? (n / 1000).toFixed(1) + "k" : String(n);
    }

    function bytes(n) {
        return n >= 1e9 ? (n / 1e9).toFixed(1) + " GB" : n >= 1e6 ? Math.round(n / 1e6) + " MB" : Math.max(1, Math.round(n / 1e3)) + " kB";
    }

    function ago(seconds) {
        const days = Math.floor((Date.now() / 1000 - seconds) / 86400);
        const say = (n, unit) => n + " " + unit + (n === 1 ? "" : "s") + " ago";
        return days < 1 ? "today" : days < 14 ? say(days, "day") : days < 60 ? say(Math.round(days / 7), "week")
            : days < 730 ? say(Math.round(days / 30), "month") : say(Math.round(days / 365), "year");
    }

    function share(pop) {
        return (pop >= 10 ? Math.round(pop) : pop) + " %";
    }

    function address(link) {
        return link[2] ? "YouTube: " + link[2] : link[1].replace(/^https?:\/\/(www\.)?/, "").replace(/\/$/, "");
    }

    // what is worth knowing about a package at a glance: [{ text, tone }]
    function facts(p) {
        if (!p)
            return [];
        const list = [];
        const add = (text, tone) => list.push({ text: text, tone: tone ?? "" });
        if (p.installed) {
            const behind = p.installed !== p.version && p.repo !== "aur" && p.repo !== "local";
            add(String.fromCodePoint(0xF012C) + " installed" + (behind ? ": " + p.installed + ", " + p.version + " is out" : ""), "accent");
        }
        if (p.repo === "aur") {
            add("from the AUR");
            add(String.fromCodePoint(0xF04CE) + " " + amount(p.votes) + (p.votes === 1 ? " vote" : " votes"));
        }
        if (p.pop > 0)
            add("on " + share(p.pop) + " of Arch machines");
        if (p.flagged)
            add("flagged out of date " + ago(p.flagged), "warn");
        if (p.repo === "aur")
            add(p.maintainer ? "kept by " + p.maintainer : "nobody keeps it", p.maintainer ? "" : "warn");
        if (p.built)
            add((p.repo === "aur" ? "changed " : "built ") + ago(p.built));
        if (p.size)
            add(bytes(p.size));
        if (p.license)
            add(p.license.length > 34 ? p.license.slice(0, 32) + "…" : p.license);
        if (p.developer)
            add("by " + p.developer);
        for (const c of p.cats)
            add(c);
        if (p.since)
            add("installed " + ago(p.since));
        return list;
    }

    onSelectedNameChanged: {
        shots = [];
        shotsDone = false;
        shot = 0;
        detailWheel.stop();
        detail.contentY = 0;
        dwell.restart();
    }
    onIndexChanged: listWheel.stop()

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
    WlrLayershell.namespace: "quickshell:store"
    WlrLayershell.keyboardFocus: open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    IpcHandler {
        target: "store"

        function toggle(): void {
            root.open ? root.close() : root.show();
        }

        function close(): void {
            root.close();
        }

        // open on a search, or on a category ("installed", "aur", "games"...)
        function find(text: string): void {
            input.text = text;
            root.query = text;
            root.index = 0;
            root.show();
            root.keep = false;
        }

        function category(key: string): void {
            root.cat = key;
            root.index = 0;
            root.show();
            root.keep = false;
        }
    }

    Connections {
        target: Desk

        function onStoreRequested() {
            root.show();
        }
    }

    Process {
        id: lister
        stdout: StdioCollector {
            onStreamFinished: root.listed(text)
        }
    }

    // The catalogue brings itself up to date when the store opens: at once
    // when nothing has changed, a few seconds after a system update, and once
    // a week a download of the AUR's package list.
    Process {
        id: refresher
        stdout: SplitParser {
            onRead: line => {
                let step;
                try {
                    step = JSON.parse(line);
                } catch (e) {
                    return;
                }
                if (step.stage && !step.failed)
                    root.stage = step.stage;
                if (step.done)
                    root.stage = "";
                if (step.ready || (step.done && step.changed)) {
                    root.keep = true;
                    root.ask();
                }
            }
        }
        onExited: root.stage = ""
    }

    // the pictures of a package are fetched once it has been looked at for a moment
    Process {
        id: shooter
        stdout: SplitParser {
            onRead: line => {
                let got;
                try {
                    got = JSON.parse(line);
                } catch (e) {
                    return;
                }
                if (got.name !== root.selectedName)
                    return;
                if (got.done)
                    root.shotsDone = true;
                else
                    root.shots = root.shots.concat([got]).sort((a, b) => a.n - b.n);
            }
        }
    }

    Timer {
        id: dwell
        interval: 320
        onTriggered: {
            if (root.open && root.selected && (root.selected.shots > 0 || root.selected.card))
                shooter.exec([Quickshell.shellPath("store.py"), "shots", root.selectedName]);
        }
    }

    Timer {
        id: typing
        interval: 110
        onTriggered: root.ask()
    }

    // ---- pieces ----

    component PackageIcon: Item {
        id: tile

        property var pkg: null
        property int size: 36
        readonly property string icon: pkg?.icon ?? ""
        // the catalogue's icon; else, for what is installed, the icon theme's
        readonly property string path: {
            if (icon.startsWith("/"))
                return "file://" + icon;
            const names = icon !== "" ? [icon] : pkg?.installed ? [pkg.name, pkg.name.replace(/-(bin|git|desktop|appimage)$/, "")] : [];
            for (const name of names) {
                const found = Quickshell.iconPath(name, true);
                if (found !== "")
                    return found;
            }
            return "";
        }

        width: size
        height: size

        Image {
            id: picture
            anchors.fill: parent
            visible: status === Image.Ready
            source: tile.path
            sourceSize.width: tile.size * 2
            sourceSize.height: tile.size * 2
            fillMode: Image.PreserveAspectFit
            asynchronous: true
        }

        Box {
            anchors.fill: parent
            visible: !picture.visible
            radius: Style.soft ? Math.min(Style.radiusMid, width / 4) : 0
            color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.08)

            Text {
                anchors.centerIn: parent
                text: String.fromCodePoint(0xF03D7)
                color: Theme.dim
                font.family: Theme.font
                font.pixelSize: tile.size * 0.56
            }
        }
    }

    component Chip: Box {
        id: chip

        property string text: ""
        property string tone: ""

        width: Math.min(label.implicitWidth + 18, parent?.width ?? 400)
        height: 24
        radius: Style.pill(height)
        color: tone === "accent" ? Qt.rgba(Theme.border.r, Theme.border.g, Theme.border.b, 0.32)
            : tone === "warn" ? Qt.rgba(root.warn.r, root.warn.g, root.warn.b, 0.18)
            : Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.08)

        Text {
            id: label
            anchors.centerIn: parent
            width: Math.min(implicitWidth, parent.width - 18)
            text: chip.text
            textFormat: Text.PlainText
            elide: Text.ElideRight
            color: chip.tone === "warn" ? root.warn : Theme.text
            opacity: 0.9
            font.family: Theme.font
            font.pixelSize: Theme.fontSize - 4
        }
    }

    component Line: Rectangle {
        color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.1)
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

        readonly property int side: 228     // the categories
        readonly property int middle: 430   // the list

        anchors.centerIn: parent
        width: Math.min(parent.width - 80, 1280)
        height: Math.min(parent.height - 100, 800)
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

        // ---- search ----
        Text {
            x: root.pad
            anchors.verticalCenter: input.verticalCenter
            text: String.fromCodePoint(0xF049A)
            color: Theme.dim
            font.family: Theme.font
            font.pixelSize: 22
        }

        TextInput {
            id: input

            x: root.pad + 38
            width: parent.width - 2 * root.pad - 38 - busy.width - 16
            height: 62
            verticalAlignment: TextInput.AlignVCenter
            focus: true
            clip: true
            color: Theme.text
            selectionColor: Theme.border
            font.family: Theme.font
            font.pixelSize: 20
            onTextEdited: root.search(text)

            Keys.onPressed: event => {
                const ctrl = event.modifiers & Qt.ControlModifier;
                const shift = event.modifiers & Qt.ShiftModifier;
                event.accepted = true;
                if (event.key === Qt.Key_Escape)
                    root.close();
                else if (shift && event.key === Qt.Key_Down)
                    detailWheel.scrollBy(150, true);
                else if (shift && event.key === Qt.Key_Up)
                    detailWheel.scrollBy(-150, true);
                else if (shift && event.key === Qt.Key_Right)
                    root.turn(1);
                else if (shift && event.key === Qt.Key_Left)
                    root.turn(-1);
                else if (event.key === Qt.Key_Down || (ctrl && (event.key === Qt.Key_J || event.key === Qt.Key_N)))
                    root.move(1);
                else if (event.key === Qt.Key_Up || (ctrl && (event.key === Qt.Key_K || event.key === Qt.Key_P)))
                    root.move(-1);
                else if (event.key === Qt.Key_PageDown)
                    root.move(8);
                else if (event.key === Qt.Key_PageUp)
                    root.move(-8);
                else if (event.key === Qt.Key_Tab)
                    root.step(1);
                else if (event.key === Qt.Key_Backtab)
                    root.step(-1);
                else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter)
                    root.install();
                else if (ctrl && event.key === Qt.Key_D)
                    root.remove();
                else if (ctrl && event.key === Qt.Key_O)
                    root.follow("Website");
                else if (ctrl && event.key === Qt.Key_S)
                    root.follow("Source");
                else if (ctrl && event.key === Qt.Key_I)
                    root.follow("Package");
                else if (ctrl && event.key === Qt.Key_B)
                    root.follow("PKGBUILD");
                else if (ctrl && event.key === Qt.Key_Y)
                    root.follow("Videos");
                else if (ctrl && event.key === Qt.Key_R)
                    root.update();
                else
                    event.accepted = false;
            }

            Text {
                visible: input.text === ""
                anchors.verticalCenter: parent.verticalCenter
                text: "Search apps and packages"
                color: Theme.dim
                opacity: 0.6
                font: input.font
            }
        }

        Text {
            id: busy
            anchors.right: parent.right
            anchors.rightMargin: root.pad
            anchors.verticalCenter: input.verticalCenter
            text: root.stage !== "" ? root.stage + "…" : ""
            color: Theme.dim
            font.family: Theme.font
            font.pixelSize: Theme.fontSize - 3
        }

        Line {
            y: 62
            width: parent.width
            height: 1
        }

        // ---- categories ----
        Column {
            x: 8
            y: 71
            width: box.side - 16

            Repeater {
                model: root.cats

                Item {
                    id: entry

                    required property var modelData
                    readonly property bool current: modelData.key === root.cat
                    // the AUR and what is installed stand apart from the kinds of app
                    readonly property bool apart: modelData.key === "aur"

                    width: parent.width
                    height: apart ? 46 : 34

                    Line {
                        visible: entry.apart
                        x: 10
                        y: 5
                        width: parent.width - 20
                        height: 1
                    }

                    Box {
                        y: parent.height - 33
                        width: parent.width
                        height: 32
                        radius: Style.radiusSmall
                        color: entry.current ? Qt.rgba(Theme.border.r, Theme.border.g, Theme.border.b, 0.28)
                            : entryArea.containsMouse ? Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.06) : "transparent"

                        Text {
                            x: 12
                            anchors.verticalCenter: parent.verticalCenter
                            width: parent.width - 24 - number.width - 6
                            text: entry.modelData.label
                            elide: Text.ElideRight
                            color: Theme.text
                            opacity: entry.current ? 1 : 0.85
                            font.family: Theme.font
                            font.pixelSize: Theme.fontSize - 2
                        }

                        Text {
                            id: number
                            anchors.right: parent.right
                            anchors.rightMargin: 12
                            anchors.verticalCenter: parent.verticalCenter
                            text: entry.modelData.count > 0 ? root.amount(entry.modelData.count) : ""
                            color: entry.current ? Theme.text : Theme.dim
                            opacity: entry.current ? 0.7 : 1
                            font.family: Theme.font
                            font.pixelSize: Theme.fontSize - 5
                        }

                        MouseArea {
                            id: entryArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.choose(entry.modelData.key)
                        }
                    }
                }
            }
        }

        Line {
            x: box.side
            y: 63
            width: 1
            height: parent.height - 63 - 40
        }

        // ---- the list ----
        ListView {
            id: list

            x: box.side + 9
            y: 71
            width: box.middle - 16
            height: parent.height - 71 - 48
            clip: true
            interactive: false   // the wheel is ours (WheelScroll)
            boundsBehavior: Flickable.StopAtBounds
            model: root.rows
            currentIndex: root.index
            highlightMoveDuration: 110
            highlightResizeDuration: 0
            highlight: Box {
                radius: Style.radiusSmall
                color: Qt.rgba(Theme.border.r, Theme.border.g, Theme.border.b, 0.28)
            }

            WheelScroll {
                id: listWheel
                view: list
                notch: 2 * root.rowHeight
            }

            delegate: Item {
                id: row

                required property var modelData
                required property int index
                // on the highlight the dim colour is too faint to read
                readonly property color quiet: index === root.index ? Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.72) : Theme.dim

                width: list.width
                height: root.rowHeight

                PackageIcon {
                    x: 10
                    anchors.verticalCenter: parent.verticalCenter
                    pkg: row.modelData
                    size: 36
                }

                Text {
                    x: 58
                    y: 9
                    width: parent.width - 58 - 12 - marks.width - 8
                    text: row.modelData.title
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    color: Theme.text
                    font.family: Theme.font
                    font.pixelSize: Theme.fontSize - 1
                }

                Text {
                    x: 58
                    y: 31
                    width: parent.width - 58 - 12 - liked.width - 10
                    text: row.modelData.summary
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    color: row.quiet
                    font.family: Theme.font
                    font.pixelSize: Theme.fontSize - 4
                }

                // installed, and where it comes from when that is not the repositories
                Row {
                    id: marks
                    anchors.right: parent.right
                    anchors.rightMargin: 12
                    y: 10
                    spacing: 6

                    Text {
                        visible: row.modelData.installed !== ""
                        anchors.verticalCenter: parent.verticalCenter
                        text: String.fromCodePoint(0xF012C)
                        color: Theme.text
                        font.family: Theme.font
                        font.pixelSize: Theme.fontSize - 2
                    }

                    Box {
                        visible: row.modelData.repo === "aur" || row.modelData.repo === "local"
                        anchors.verticalCenter: parent.verticalCenter
                        width: origin.implicitWidth + 12
                        height: 18
                        radius: Style.pill(height)
                        color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.1)

                        Text {
                            id: origin
                            anchors.centerIn: parent
                            text: row.modelData.repo === "aur" ? "AUR" : "local"
                            color: Theme.text
                            opacity: 0.8
                            font.family: Theme.font
                            font.pixelSize: Theme.fontSize - 6
                        }
                    }
                }

                Text {
                    id: liked
                    anchors.right: parent.right
                    anchors.rightMargin: 12
                    y: 32
                    text: row.modelData.pop >= 0.5 ? root.share(row.modelData.pop)
                        : row.modelData.votes > 0 ? String.fromCodePoint(0xF04CE) + " " + root.amount(row.modelData.votes) : ""
                    color: row.quiet
                    font.family: Theme.font
                    font.pixelSize: Theme.fontSize - 5
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.index = row.index
                }
            }
        }

        // nothing in the list: say why
        Column {
            visible: root.open && root.rows.length === 0 && !root.waiting
            anchors.centerIn: list
            width: list.width - 40
            spacing: 10

            Text {
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.WordWrap
                text: root.status.building ? "Putting the catalogue together: a few seconds, the first time"
                    : root.bare ? "Arch's app catalogue is not installed. It is where the names, icons, categories and screenshots of desktop apps come from; searching works without it."
                    : root.cat === "all" ? "Nothing by that name, in the repositories or on the AUR" : "Nothing like that here"
                color: Theme.dim
                font.family: Theme.font
                font.pixelSize: Theme.fontSize - 2
            }

            Text {
                visible: root.bare
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                text: "Enter installs it (" + (root.status.cataloguePackage ?? "") + ", 21 MB)"
                color: Theme.text
                font.family: Theme.font
                font.pixelSize: Theme.fontSize - 2
            }
        }

        Line {
            x: box.side + box.middle
            y: 63
            width: 1
            height: parent.height - 63 - 40
        }

        // ---- the selected package ----
        Flickable {
            id: detail

            x: box.side + box.middle + 1 + root.pad
            y: 63
            width: parent.width - x - root.pad
            height: parent.height - 63 - 41
            clip: true
            interactive: false
            boundsBehavior: Flickable.StopAtBounds
            contentWidth: width
            contentHeight: about.height + 2 * root.pad
            visible: root.selected !== null

            WheelScroll {
                id: detailWheel
                view: detail
                notch: 150
            }

            Column {
                id: about

                y: root.pad
                width: detail.width
                spacing: 16

                // what it is
                Item {
                    width: parent.width
                    height: Math.max(64, heading.height)

                    PackageIcon {
                        pkg: root.selected
                        size: 64
                    }

                    Column {
                        id: heading
                        x: 80
                        width: parent.width - 80 - act.width - 14
                        spacing: 3

                        Text {
                            width: parent.width
                            text: root.selected?.title ?? ""
                            textFormat: Text.PlainText
                            elide: Text.ElideRight
                            color: Theme.text
                            font.family: Theme.font
                            font.pixelSize: 22
                        }

                        Text {
                            width: parent.width
                            text: root.selected ? root.selected.name + "  " + root.selected.version : ""
                            textFormat: Text.PlainText
                            elide: Text.ElideRight
                            color: Theme.dim
                            font.family: Theme.font
                            font.pixelSize: Theme.fontSize - 4
                        }

                        Text {
                            width: parent.width
                            text: root.selected?.summary ?? ""
                            textFormat: Text.PlainText
                            wrapMode: Text.WordWrap
                            maximumLineCount: 2
                            elide: Text.ElideRight
                            color: Theme.text
                            opacity: 0.85
                            font.family: Theme.font
                            font.pixelSize: Theme.fontSize - 2
                        }
                    }

                    // what Enter does, for the pointer
                    Box {
                        id: act

                        readonly property bool there: (root.selected?.installed ?? "") !== ""

                        anchors.right: parent.right
                        y: 4
                        width: actText.implicitWidth + 26
                        height: 32
                        radius: Style.radiusSmall
                        color: there ? Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, actArea.containsMouse ? 0.14 : 0.08)
                            : Qt.rgba(Theme.border.r, Theme.border.g, Theme.border.b, actArea.containsMouse ? 0.75 : 0.55)

                        Text {
                            id: actText
                            anchors.centerIn: parent
                            text: act.there ? "Remove" : "Install"
                            color: Theme.text
                            font.family: Theme.font
                            font.pixelSize: Theme.fontSize - 2
                        }

                        MouseArea {
                            id: actArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: act.there ? root.remove() : root.install()
                        }
                    }
                }

                Flow {
                    width: parent.width
                    spacing: 6

                    Repeater {
                        model: root.facts(root.selected)

                        Chip {
                            required property var modelData
                            text: modelData.text
                            tone: modelData.tone
                        }
                    }
                }

                // its pictures: screenshots, or for a package without any the
                // card of its GitHub repository
                Item {
                    id: frame

                    readonly property bool wanted: root.selected !== null && (root.selected.shots > 0 || root.selected.card)
                    readonly property var now: root.shots[Math.min(root.shot, root.shots.length - 1)] ?? null

                    visible: wanted && !(root.shotsDone && root.shots.length === 0)
                    width: parent.width
                    height: Math.round(width * 0.46)

                    Clip {
                        anchors.fill: parent
                        radius: Style.radiusMid

                        Rectangle {
                            anchors.fill: parent
                            color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.05)
                        }

                        Text {
                            visible: frame.now === null
                            anchors.centerIn: parent
                            text: "fetching pictures"
                            color: Theme.dim
                            opacity: 0.7
                            font.family: Theme.font
                            font.pixelSize: Theme.fontSize - 4
                        }

                        Image {
                            anchors.fill: parent
                            source: frame.now ? "file://" + frame.now.path : ""
                            sourceSize.width: 1400
                            fillMode: Image.PreserveAspectFit
                            asynchronous: true
                            opacity: status === Image.Ready ? 1 : 0
                            Behavior on opacity { NumberAnimation { duration: 140 } }
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        enabled: root.shots.length > 1
                        cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                        onClicked: root.turn(1)
                    }

                    Box {
                        visible: root.shots.length > 1
                        anchors.right: parent.right
                        anchors.bottom: parent.bottom
                        anchors.margins: 8
                        width: place.implicitWidth + 16
                        height: 22
                        radius: Style.pill(height)
                        color: Qt.rgba(Theme.base.r, Theme.base.g, Theme.base.b, 0.8)

                        Text {
                            id: place
                            anchors.centerIn: parent
                            text: (Math.min(root.shot, root.shots.length - 1) + 1) + " of " + root.shots.length + "  ·  Shift ← →"
                            color: Theme.text
                            font.family: Theme.font
                            font.pixelSize: Theme.fontSize - 5
                        }
                    }
                }

                Text {
                    visible: text !== ""
                    width: parent.width
                    text: root.selected?.desc ?? ""
                    textFormat: Text.PlainText
                    wrapMode: Text.WordWrap
                    lineHeight: 1.25
                    color: Theme.text
                    opacity: 0.88
                    font.family: Theme.font
                    font.pixelSize: Theme.fontSize - 2
                }

                Text {
                    visible: (root.selected?.holds.length ?? 0) > 1
                    width: parent.width
                    text: "In this package: " + (root.selected?.holds ?? []).join(", ")
                    textFormat: Text.PlainText
                    wrapMode: Text.WordWrap
                    color: Theme.dim
                    font.family: Theme.font
                    font.pixelSize: Theme.fontSize - 3
                }

                Text {
                    visible: root.selected?.repo === "aur"
                    width: parent.width
                    text: "AUR packages are recipes written by other users and built on this machine. " + (root.status.helper === "pacman" ? "They need an AUR helper such as yay." : "Look the PKGBUILD over first: " + root.status.helper + " offers to show it.")
                    wrapMode: Text.WordWrap
                    color: Theme.dim
                    font.family: Theme.font
                    font.pixelSize: Theme.fontSize - 3
                }

                // where to read and see more
                Column {
                    width: parent.width

                    Line {
                        width: parent.width
                        height: 1
                    }

                    Repeater {
                        model: root.links

                        Item {
                            id: link

                            required property var modelData

                            width: parent.width
                            height: 32

                            Rectangle {
                                anchors.fill: parent
                                anchors.leftMargin: -8
                                anchors.rightMargin: -8
                                radius: Style.radiusSmall
                                color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, linkArea.containsMouse ? 0.06 : 0)
                            }

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                width: 84
                                text: link.modelData[0]
                                color: Theme.dim
                                font.family: Theme.font
                                font.pixelSize: Theme.fontSize - 3
                            }

                            Text {
                                x: 84
                                anchors.verticalCenter: parent.verticalCenter
                                width: parent.width - 84 - hint.width - 12
                                text: root.address(link.modelData)
                                textFormat: Text.PlainText
                                elide: Text.ElideRight
                                color: Theme.text
                                opacity: 0.9
                                font.family: Theme.font
                                font.pixelSize: Theme.fontSize - 3
                            }

                            Text {
                                id: hint
                                anchors.right: parent.right
                                anchors.verticalCenter: parent.verticalCenter
                                text: "Ctrl " + root.keys[link.modelData[0]]
                                color: Theme.dim
                                font.family: Theme.font
                                font.pixelSize: Theme.fontSize - 5
                            }

                            MouseArea {
                                id: linkArea
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.follow(link.modelData[0])
                            }
                        }
                    }
                }
            }
        }

        // ---- what there is, and what the keys do ----
        Line {
            y: parent.height - 41
            width: parent.width
            height: 1
        }

        Text {
            x: root.pad
            y: parent.height - 40
            height: 40
            verticalAlignment: Text.AlignVCenter
            text: root.status.building ? ""
                : root.amount(root.status.apps) + " apps  ·  " + root.amount(root.status.official) + " packages"
                    + (root.status.aur > 0 ? "  ·  " + root.amount(root.status.aur) + " on the AUR"
                        + (root.status.aurDays > 0 ? " (as of " + root.status.aurDays + (root.status.aurDays === 1 ? " day" : " days") + " ago)" : "") : "")
            color: Theme.dim
            font.family: Theme.font
            font.pixelSize: Theme.fontSize - 4
        }

        Text {
            anchors.right: parent.right
            anchors.rightMargin: root.pad
            y: parent.height - 40
            height: 40
            verticalAlignment: Text.AlignVCenter
            text: (!root.selected ? "" : root.selected.installed ? "Ctrl D removes it" : "Enter installs it with " + (root.status.helper ?? "pacman"))
                + (root.selected ? "  ·  " : "") + "Tab: categories  ·  Ctrl R: update the catalogue"
            color: Theme.dim
            font.family: Theme.font
            font.pixelSize: Theme.fontSize - 4
        }
    }
}
