import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland

// App launcher that knows what is already running. Apps with an open window
// show which workspace they are on and a live preview; Enter goes to that
// window instead of starting a second copy (Shift+Enter starts one anyway).
// Open windows without a launcher entry are listed too, "= 2*21" calculates,
// and the apps you launch most float to the top. The shows and films of the
// Plex server are found by their titles and open in the Plex app (plex.py).
PanelWindow {
    id: root

    property bool open: false
    property string query: ""
    property int index: 0
    property int winIndex: 0      // which window of the selected app is previewed
    property var counts: ({})     // launches per app id, kept between sessions
    property var pending: null    // what to do once the panel has gone
    property var media: []        // the Plex library: what plex.py sync last found
    property var deck: []         // and what there is to continue watching

    readonly property string terminal: "ghostty"
    readonly property var apps: DesktopEntries.applications.values.filter(a => !a.noDisplay)
    readonly property var results: open ? build(query.trim().toLowerCase(), apps, Desk.windows, counts) : []
    readonly property var current: results[index] ?? null
    readonly property var currentWindow: current && current.wins.length ? current.wins[winIndex % current.wins.length] : null

    // ---- matching windows to apps ------------------------------------

    function windowClass(win) {
        return (win.wayland?.appId ?? win.lastIpcObject.class ?? "").toLowerCase();
    }

    // Browser "--app=" web apps get a window class derived from the URL.
    function webClass(entry) {
        const cmd = entry.command ?? [];
        const app = cmd.find(arg => arg.startsWith("--app="));
        if (!app || !cmd.length)
            return "";
        const m = app.match(/^--app=[a-z]+:\/\/([^\/?#]+)/);
        if (!m)
            return "";
        const prefix = /brave/.test(cmd[0]) ? "brave-" : "chrome-";
        return (prefix + m[1] + "__").toLowerCase();
    }

    function windowsOf(entry, wins) {
        if (entry.runInTerminal)
            return [];
        const web = webClass(entry);
        const id = entry.id.toLowerCase();
        const startup = (entry.startupClass ?? "").toLowerCase();
        return wins.filter(win => {
            const cls = windowClass(win);
            if (cls === "")
                return false;
            return web ? cls.startsWith(web) : cls === id || (startup !== "" && cls === startup);
        });
    }

    // ---- searching ----------------------------------------------------

    // 0 = no match; higher is better. Prefix beats word start beats
    // substring beats letters-in-order.
    readonly property var actions: [
        {
            name: "Themes",
            detail: "Theme and wallpaper gallery",
            keywords: "theme wallpaper background colours colors farv appearance",
            glyph: String.fromCodePoint(0xF03D8),
            run: () => Desk.themePickerRequested()
        },
        {
            name: "Wallpapers",
            detail: "Pick a wallpaper from any theme",
            keywords: "wallpaper background picture image desktop farv",
            glyph: String.fromCodePoint(0xF02E9),
            run: () => Desk.wallpaperPickerRequested()
        },
        {
            name: "App store",
            detail: "Find, look at and install software",
            keywords: "apps software packages programs install remove uninstall pacman yay aur store shop discover",
            glyph: String.fromCodePoint(0xF049A),
            run: () => Desk.storeRequested()
        },
        {
            name: "Continue watching",
            detail: "What is begun or next up in Plex",
            keywords: "continue watching resume plex tv show film movie on deck next episode",
            glyph: String.fromCodePoint(0xF040A),
            fill: "continue ",   // typed for you: the list of them
            needs: "deck"
        },
        {
            name: "Clipboard",
            detail: "Clipboard history",
            keywords: "clipboard history copy paste cliphist",
            glyph: String.fromCodePoint(0xF014C),
            run: () => Desk.clipboardRequested()
        },
        {
            name: "Emoji",
            detail: "Emoji picker",
            keywords: "emoji smiley emoticon symbols",
            glyph: String.fromCodePoint(0xF01F5),
            run: () => Desk.emojiRequested()
        },
        {
            name: "Screenshot",
            detail: "A region, a window or the screen",
            keywords: "screenshot capture grab snip picture print screen",
            glyph: String.fromCodePoint(0xF0100),
            run: () => Desk.screenshotRequested()
        },
        {
            name: "Arrange windows",
            detail: "Tiles, main + stack, columns\u2026 with keys for each",
            keywords: "arrange layout tiling tile windows main stack master columns swap flip rotate",
            glyph: String.fromCodePoint(0xF0570),
            run: () => Layouts.panelRequested()
        },
        {
            name: "Close other apps",
            detail: "Every window but those of the app in use",   // build() says which and how many
            keywords: "close quit kill exit all other others apps windows everything clean tidy",
            glyph: String.fromCodePoint(0xF0156),
            others: true,
            run: () => root.others(Desk.windows).forEach(win => Desk.dispatch('hl.dsp.window.close({ window = "address:0x' + win.address.replace(/^0x/, "") + '" })'))
        },
        {
            name: "Swap windows",
            detail: "Number the windows and swap two of them",
            keywords: "swap exchange move windows numbers places",
            glyph: String.fromCodePoint(0xF04E1),
            run: () => Desk.swapRequested()
        }
    ].concat(Style.available.map(style => ({
        name: "Style: " + style,
        detail: style === Style.name ? "The look in use now" : "Switch the look of windows and panels",
        keywords: "style look shape mode rounded corners sharp soft " + style,
        glyph: String.fromCodePoint(0xF0831),
        run: () => Style.use(style)
    })))

    // The windows of every app but the one in use: the one whose window had
    // the focus when the launcher opened (the first of wins).
    function others(wins) {
        const mine = wins.length ? windowClass(wins[0]) : "";
        return wins.filter(win => windowClass(win) !== mine);
    }

    function match(q, text) {
        const s = (text ?? "").toLowerCase();
        if (s === "")
            return 0;
        const at = s.indexOf(q);
        if (at === 0)
            return 100;
        if (at > 0)
            return /[\s\-_.:]/.test(s[at - 1]) ? 80 : 60;
        let j = 0;
        for (let i = 0; i < s.length && j < q.length; i++) {
            if (s[i] === q[j])
                j++;
        }
        return j === q.length ? 25 : 0;
    }

    function calculate(text) {
        const expr = text.replace(/^=/, "").trim();
        if (!/^[\d\s+\-*\/().,%^]+$/.test(expr) || !/\d/.test(expr) || !/[+\-*\/%^]/.test(expr))
            return null;
        try {
            const value = Function('"use strict"; return (' + expr.replace(/,/g, ".").replace(/\^/g, "**") + ')')();
            return typeof value === "number" && isFinite(value) ? String(Math.round(value * 1e10) / 1e10) : null;
        } catch (e) {
            return null;
        }
    }

    function build(q, apps, wins, counts) {
        const items = [];
        const claimed = new Set();

        for (const entry of apps) {
            const mine = windowsOf(entry, wins);
            mine.forEach(win => claimed.add(win));
            let score = 1;
            if (q !== "") {
                score = Math.max(match(q, entry.name), 0.8 * match(q, entry.genericName), 0.6 * match(q, [].concat(entry.keywords ?? []).join(" ")), 0.5 * match(q, entry.id), ...mine.map(win => 0.7 * match(q, win.title)));
                // letters-in-order only counts on the name itself
                if (score < 25)
                    continue;
            }
            const used = counts[entry.id] ?? 0;
            items.push({
                entry: entry,
                name: entry.name,
                detail: entry.genericName || entry.comment || "",
                wins: mine,
                // running apps first (most recently used window first), then most launched
                rank: score + (mine.length ? 12 - Math.min(10, wins.indexOf(mine[0])) * 0.5 : 0) + Math.min(used, 10)
            });
        }

        // open windows that no launcher entry accounts for
        for (const win of wins) {
            if (claimed.has(win))
                continue;
            const score = q === "" ? 1 : Math.max(match(q, win.title), 0.8 * match(q, windowClass(win)));
            if (score === 0)
                continue;
            items.push({ entry: null, name: win.title, detail: windowClass(win), wins: [win], rank: score + 5 });
        }

        // things the shell itself can do
        // what there is to go on with in Plex, for "continue" (or "resume"),
        // with more typed after it to narrow them down; the one watched last first
        const going = q.match(/^(continue|resume)\b\s*(.*)$/);
        if (going) {
            deck.forEach((d, i) => {
                if (going[2] !== "" && match(going[2], d.title) < 60)
                    return;
                items.push({
                    entry: null,
                    name: d.title,
                    detail: d.detail + (d.episode ? " \u00b7 " + d.episode : ""),
                    summary: d.summary,
                    poster: d.poster,
                    wins: [],
                    glyph: String.fromCodePoint(0xF040A),
                    run: () => Quickshell.execDetached([Quickshell.shellPath("plex.py"), "open", d.key]),
                    rank: 1000 - i
                });
            });
        }

        for (const action of actions) {
            if (action.needs === "deck" && (deck.length === 0 || going))
                continue;
            let detail = action.detail;
            if (action.others) {
                // only when typed for, and when there is something to close
                const n = others(wins).length;
                if (q === "" || n === 0)
                    continue;
                const kept = apps.find(entry => windowsOf(entry, wins).includes(wins[0]))?.name ?? windowClass(wins[0]);
                detail = "Closes " + n + (n === 1 ? " window" : " windows") + ", keeps " + kept;
            }
            const score = q === "" ? 1 : Math.max(match(q, action.name), 0.6 * match(q, action.keywords));
            if (score >= 25 || q === "")
                items.push({ entry: null, name: action.name, detail: detail, wins: [], glyph: action.glyph, run: action.run, fill: action.fill, hint: action.others ? "enter  close them" : "", rank: score });
        }

        // The shows and films of the Plex server: only when something is
        // typed, by title, or all of them for "plex", "tv", "film" and the like.
        if (q !== "") {
            for (const m of media) {
                const film = m.kind === "movie";
                // (a title has to hold what is typed: letters in order find too much in long ones)
                const title = match(q, m.title);
                const score = Math.max(title >= 60 ? title : 0, 0.5 * match(q, film ? "plex film movie" : "plex tv show series"));
                if (score < 25)
                    continue;
                items.push({
                    entry: null,
                    name: m.title,
                    detail: m.detail,
                    summary: m.summary,
                    poster: m.poster,
                    wins: [],
                    glyph: String.fromCodePoint(film ? 0xF0381 : 0xF0502),
                    run: () => Quickshell.execDetached([Quickshell.shellPath("plex.py"), "open", m.key]),
                    // an app of the same name comes first; among themselves, the one watched last
                    rank: score - 1 + Math.min(0.9, m.seen / 1e10)
                });
            }
        }

        items.sort((a, b) => b.rank - a.rank || a.name.localeCompare(b.name));

        const answer = calculate(q);
        if (answer !== null)
            items.unshift({ entry: null, name: answer, detail: "copy the result", wins: [], calc: true });
        return items.slice(0, 60);
    }

    // ---- acting ---------------------------------------------------------

    function show() {
        query = "";
        input.text = "";
        index = 0;
        winIndex = 0;
        pending = null;
        Hyprland.refreshToplevels();
        Style.refresh();
        plexSync.running = true;   // does nothing when the library is fresh
        open = true;
        input.forceActiveFocus();
    }

    function close() {
        open = false;
    }

    // Hyprland hands focus back to the old window when this panel (which holds
    // the keyboard) goes away, so switching and launching wait until it is gone.
    function leaveThen(action) {
        pending = action;
        close();
    }

    function launch(entry) {
        const next = Object.assign({}, counts);
        next[entry.id] = (next[entry.id] ?? 0) + 1;
        counts = next;
        store.setText(JSON.stringify(next));
        if (entry.runInTerminal)
            Quickshell.execDetached([terminal, "-e"].concat(entry.command));
        else
            entry.execute();
    }

    function activate(item, fresh) {
        if (!item)
            return;
        if (item.calc) {
            Quickshell.execDetached(["wl-copy", item.name]);
            close();
        } else if (item.fill) {
            // stays open, with that typed
            input.text = item.fill;
            query = item.fill;
            index = 0;
            winIndex = 0;
        } else if (item.run) {
            leaveThen(item.run);
        } else if (item.wins.length && !(fresh && item.entry)) {
            const win = item.wins[winIndex % item.wins.length];
            leaveThen(() => Desk.focusWindow(win));
        } else if (item.entry) {
            leaveThen(() => launch(item.entry));
        }
    }

    function move(delta) {
        if (results.length === 0)
            return;
        index = Math.max(0, Math.min(results.length - 1, index + delta));
        winIndex = 0;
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
    WlrLayershell.namespace: "quickshell:launcher"
    WlrLayershell.keyboardFocus: open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    IpcHandler {
        target: "launcher"

        function toggle(): void {
            root.open ? root.close() : root.show();
        }

        function close(): void {
            root.close();
        }
    }

    FileView {
        id: store
        path: Quickshell.statePath("launcher.json")
        printErrors: false
        onLoaded: {
            try {
                root.counts = JSON.parse(text());
            } catch (e) {}
        }
    }

    // the Plex library, as plex.py keeps it; empty without a token for the server
    FileView {
        path: (Quickshell.env("XDG_CACHE_HOME") || Quickshell.env("HOME") + "/.cache") + "/quickshell-plex/library.json"
        printErrors: false
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            try {
                const library = JSON.parse(text());
                root.media = library.items ?? [];
                root.deck = library.deck ?? [];
            } catch (e) {}
        }
    }

    Process {
        id: plexSync
        command: [Quickshell.shellPath("plex.py"), "sync"]
    }

    Timer {
        id: afterUnmap
        interval: 30
        onTriggered: {
            const action = root.pending;
            root.pending = null;
            if (action)
                action();
        }
    }

    // Hyprland only reports window geometry when asked
    Timer {
        interval: 700
        repeat: true
        running: root.visible
        onTriggered: Hyprland.refreshToplevels()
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
            id: prompt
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
            y: 0
            width: parent.width - 80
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
                root.winIndex = 0;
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
                    root.move(8);
                else if (event.key === Qt.Key_PageUp)
                    root.move(-8);
                else if (event.key === Qt.Key_Tab)
                    root.winIndex += 1;
                else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter)
                    root.activate(root.current, event.modifiers & Qt.ShiftModifier);
                else
                    event.accepted = false;
            }

            Text {
                visible: input.text === ""
                anchors.verticalCenter: parent.verticalCenter
                text: "Search apps and windows"
                color: Theme.dim
                opacity: 0.6
                font: input.font
            }
        }

        Rectangle {
            y: 62
            width: parent.width
            height: 1
            color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.12)
        }

        // ---- results ----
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
            highlight: Box {
                radius: Style.radiusSmall
                color: Qt.rgba(Theme.border.r, Theme.border.g, Theme.border.b, 0.28)
            }

            delegate: Item {
                id: row

                required property var modelData
                required property int index
                readonly property bool current: index === root.index
                // the workspaces this app has windows on
                readonly property string places: {
                    const ids = [];
                    for (const win of modelData.wins) {
                        const id = win.workspace?.id ?? -1;
                        if (!ids.includes(id))
                            ids.push(id);
                    }
                    return ids.map(id => Desk.workspaceIcon(id) || id).join("  ");
                }

                width: list.width
                height: 46

                AppIcon {
                    id: icon
                    x: 12
                    anchors.verticalCenter: parent.verticalCenter
                    size: 28
                    item: row.modelData
                }

                Text {
                    id: name
                    x: 54
                    anchors.verticalCenter: parent.verticalCenter
                    width: Math.min(implicitWidth, parent.width - 54 - 16 - where.width - 12)
                    text: row.modelData.name
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    color: Theme.text
                    font.family: Theme.font
                    font.pixelSize: Theme.fontSize
                }

                Text {
                    anchors.left: name.right
                    anchors.leftMargin: 12
                    anchors.right: where.left
                    anchors.rightMargin: 12
                    anchors.baseline: name.baseline
                    text: row.modelData.detail
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    color: Theme.dim
                    opacity: 0.8
                    font.family: Theme.font
                    font.pixelSize: Theme.fontSize - 3
                }

                // running: which workspace it is on
                Text {
                    id: where
                    anchors.right: parent.right
                    anchors.rightMargin: 14
                    anchors.verticalCenter: parent.verticalCenter
                    text: row.places
                    textFormat: Text.PlainText
                    color: Theme.text
                    font.family: Theme.font
                    font.pixelSize: Theme.fontSize - 1
                }

                Rectangle {
                    visible: row.modelData.wins.length > 0
                    width: 2
                    height: 18
                    anchors.verticalCenter: parent.verticalCenter
                    color: Theme.text
                }

                MouseArea {
                    anchors.fill: parent
                    hoverEnabled: true
                    onPositionChanged: {
                        if (root.index !== row.index) {
                            root.index = row.index;
                            root.winIndex = 0;
                        }
                    }
                    onClicked: root.activate(row.modelData, false)
                }
            }
        }

        Text {
            visible: root.open && root.results.length === 0
            anchors.centerIn: list
            text: "nothing matches"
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

        // ---- preview ----
        Item {
            id: pane

            x: 437
            y: 63
            width: parent.width - 438
            height: parent.height - 64

            // running: the window itself, live
            Item {
                id: stage

                visible: root.currentWindow !== null
                x: 20
                y: 20
                width: parent.width - 40
                height: parent.height - 120

                readonly property real ratio: {
                    const size = root.currentWindow?.lastIpcObject.size;
                    return size && size[1] > 0 ? size[0] / size[1] : 1.6;
                }

                Box {
                    anchors.centerIn: parent
                    width: Math.min(stage.width, stage.height * stage.ratio)
                    height: width / stage.ratio
                    radius: Style.radiusMid
                    color: Qt.darker(Theme.base, 1.3)
                    border.color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.18)
                    border.width: 1

                    // the live window floats over the pane
                    Shadow {
                        depth: 1.5
                    }

                    Clip {
                        anchors.fill: parent
                        anchors.margins: 1
                        radius: Math.max(0, Style.radiusMid - 1)

                        ScreencopyView {
                            anchors.fill: parent
                            captureSource: root.visible ? (root.currentWindow?.wayland ?? null) : null
                            live: root.visible
                            layer.enabled: hasContent
                            layer.textureSize: sourceSize
                            layer.mipmap: true
                            layer.smooth: true
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.activate(root.current, false)
                    }
                }
            }

            // not running: what it is
            Column {
                visible: root.current !== null && root.currentWindow === null
                anchors.horizontalCenter: parent.horizontalCenter
                y: poster.visible ? 28 : 110
                spacing: 18

                AppIcon {
                    visible: !poster.visible
                    anchors.horizontalCenter: parent.horizontalCenter
                    size: 112
                    item: root.current
                }

                // a show or a film: its poster
                Clip {
                    id: poster

                    visible: (root.current?.poster ?? "") !== ""
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: 180
                    height: 270
                    radius: Style.radiusMid

                    Image {
                        anchors.fill: parent
                        source: poster.visible ? "file://" + root.current.poster : ""
                        sourceSize.width: 400
                        sourceSize.height: 600
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                    }
                }

                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: root.current?.name ?? ""
                    textFormat: Text.PlainText
                    color: Theme.text
                    font.family: Theme.font
                    font.pixelSize: 24
                }

                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: Math.min(implicitWidth, pane.width - 80)
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.Wrap
                    maximumLineCount: 3
                    elide: Text.ElideRight
                    text: root.current?.calc ? "" : (root.current?.entry?.comment || root.current?.summary || root.current?.detail || "")
                    textFormat: Text.PlainText
                    color: Theme.dim
                    font.family: Theme.font
                    font.pixelSize: Theme.fontSize - 2
                }
            }

            // where it is and what the keys will do
            Column {
                x: 22
                width: parent.width - 44
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 18
                spacing: 8

                Text {
                    width: parent.width
                    visible: root.currentWindow !== null
                    text: {
                        const win = root.currentWindow;
                        if (!win)
                            return "";
                        const id = win.workspace?.id ?? -1;
                        const count = root.current.wins.length;
                        return Desk.workspaceIcon(id) + "  " + Desk.workspaceName(id) + "  ·  " + win.title
                            + (count > 1 ? "   (" + (root.winIndex % count + 1) + " of " + count + ")" : "");
                    }
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    color: Theme.text
                    font.family: Theme.font
                    font.pixelSize: Theme.fontSize - 1
                }

                Text {
                    width: parent.width
                    text: {
                        const item = root.current;
                        if (!item)
                            return "";
                        if (item.poster !== undefined)
                            return "enter  open in Plex     " + item.detail;
                        if (item.hint)
                            return item.hint;
                        if (item.fill)
                            return "enter  list them";
                        if (item.run)
                            return "enter  open";
                        if (item.calc)
                            return "enter  copy";
                        if (!item.wins.length)
                            return "enter  launch";
                        return "enter  go there"
                            + (item.entry ? "     shift+enter  new window" : "")
                            + (item.wins.length > 1 ? "     tab  next window" : "");
                    }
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
