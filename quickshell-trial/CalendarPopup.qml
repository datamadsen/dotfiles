import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io

// The clock's popup: the date, a month you can page through, and the day's
// "On this day" events from the clock script. It opens on hover like a tooltip
// but stays while the pointer is inside it, so the month arrows can be used
// and a date can be clicked to see its weekday, week and distance from today.
// Scrolling over the clock or the popup also changes the month.
PopupWindow {
    id: root

    required property var bar
    property Item target: null      // the clock module
    property bool shown: false
    property bool inside: false     // pointer is over the popup
    property bool pinned: false     // opened by a click: stays until a click elsewhere
    property date today: new Date()
    property int offset: 0          // months away from the current one
    property var selected: null     // a date clicked in the grid, shown in the header
    readonly property date focus: selected ?? today
    readonly property string distance: {
        if (!selected)
            return "";
        const days = Math.round((Date.UTC(selected.getFullYear(), selected.getMonth(), selected.getDate()) - Date.UTC(today.getFullYear(), today.getMonth(), today.getDate())) / 86400000);
        if (days === 0)
            return "today";
        const n = Math.abs(days);
        const amount = n === 1 ? "1 day" : n + " days";
        return days > 0 ? "in " + amount : amount + " ago";
    }

    // the events of a selected date are looked up when it is clicked
    readonly property bool otherDay: selected !== null && !sameDay(selected, today)
    property string lookedUp: ""      // the date "found" belongs to
    property var found: null          // its events; null while fetching or when the lookup failed
    property bool fetching: false
    readonly property var events: selected && otherDay ? (lookedUp === iso(selected) && found ? found : []) : (target?.info?.events ?? [])

    // ---- my own calendar (Fastmail, through events.py) ----
    property var agenda: ({})          // "YYYY-MM" -> that month grid's events
    property string agendaProblem: ""
    readonly property string monthKey: iso(month).slice(0, 7)
    readonly property var monthEvents: agenda[monthKey] ?? []
    // "YYYY-MM-DD" -> how many events, for the dots in the grid
    readonly property var busy: {
        const days = {};
        for (const e of monthEvents)
            days[e.date] = (days[e.date] ?? 0) + 1;
        return days;
    }
    readonly property var dayEvents: {
        const day = iso(focus);
        const inGrid = monthEvents.filter(e => e.date === day);
        return inGrid.length ? inGrid : (agenda[day.slice(0, 7)] ?? []).filter(e => e.date === day);
    }

    function loadAgenda() {
        if (!shown)
            return;
        agendaProc.running = false;
        agendaProc.command = [Quickshell.shellPath("events.py"), monthKey];
        agendaProc.running = true;
    }

    onShownChanged: loadAgenda()
    onMonthKeyChanged: loadAgenda()

    Process {
        id: agendaProc
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const answer = JSON.parse(text);
                    const next = Object.assign({}, root.agenda);
                    next[answer.month] = answer.events;
                    root.agenda = next;
                    root.agendaProblem = answer.problem ?? "";
                } catch (e) {
                }
            }
        }
    }

    function iso(d) {
        if (!d)
            return "";
        return d.getFullYear() + "-" + String(d.getMonth() + 1).padStart(2, "0") + "-" + String(d.getDate()).padStart(2, "0");
    }

    onSelectedChanged: {
        if (!selected || !otherDay || !target || lookedUp === iso(selected) && found)
            return;
        lookup.running = false;
        found = null;
        lookedUp = iso(selected);
        fetching = true;
        lookup.command = ["sh", "-c", target.conf.exec + " --events " + lookedUp];
        lookup.running = true;
    }

    Process {
        id: lookup
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const answer = JSON.parse(text);
                    if (answer.date !== root.lookedUp)
                        return;
                    root.found = answer.events;
                } catch (e) {
                }
                root.fetching = false;
            }
        }
    }
    readonly property var monthNames: ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"]
    readonly property var dayNames: ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"]
    readonly property date month: new Date(today.getFullYear(), today.getMonth() + offset, 1)
    // six Monday-first weeks, so the popup keeps its height from month to month
    readonly property var weeks: {
        const start = new Date(month.getFullYear(), month.getMonth(), 1 - (month.getDay() + 6) % 7);
        const rows = [];
        for (let w = 0; w < 6; w++) {
            const days = [];
            for (let d = 0; d < 7; d++)
                days.push(new Date(start.getFullYear(), start.getMonth(), start.getDate() + w * 7 + d));
            rows.push({ week: isoWeek(days[0]), days: days });
        }
        return rows;
    }

    readonly property int pad: 18
    readonly property int cell: 38

    function isoWeek(d) {
        const t = new Date(Date.UTC(d.getFullYear(), d.getMonth(), d.getDate()));
        t.setUTCDate(t.getUTCDate() + 4 - (t.getUTCDay() || 7));
        return Math.ceil(((t - Date.UTC(t.getUTCFullYear(), 0, 1)) / 86400000 + 1) / 7);
    }

    function dayOfYear(d) {
        return Math.round((Date.UTC(d.getFullYear(), d.getMonth(), d.getDate()) - Date.UTC(d.getFullYear(), 0, 0)) / 86400000);
    }

    function sameDay(a, b) {
        return a.getFullYear() === b.getFullYear() && a.getMonth() === b.getMonth() && a.getDate() === b.getDate();
    }

    // same interface as the shared tooltip
    function show(item) {
        target = item;
        leave.stop();
        if (!shown) {
            today = new Date();
            offset = 0;
            selected = null;
            delay.restart();
        }
    }

    function hide(item) {
        delay.stop();
        leave.restart();
    }

    // A click on the clock pins the popup open, and the next one closes it.
    function click(item) {
        if (pinned) {
            close();
            return true;
        }
        target = item;
        delay.stop();
        leave.stop();
        if (!shown) {
            today = new Date();
            offset = 0;
            selected = null;
        }
        pinned = true;
        shown = true;
        return true;
    }

    function close() {
        delay.stop();
        pinned = false;
        shown = false;
    }

    // the calendar app, through the clock module's own click action
    function openCalendar() {
        const clock = target;
        close();
        if (clock)
            clock.run("on-click");
    }

    // while pinned, a click anywhere else closes it
    HyprlandFocusGrab {
        windows: [root, root.bar]
        active: root.pinned
        onCleared: root.close()
    }

    function pick(date) {
        // clicking the selected date again lets go of it
        selected = selected && sameDay(selected, date) ? null : date;
        offset = (date.getFullYear() - today.getFullYear()) * 12 + date.getMonth() - today.getMonth();
    }

    function scroll(steps) {
        if (shown)
            offset += steps;
    }

    // The window is larger than the panel so its shadow has somewhere to fall;
    // the mask keeps that margin from catching the pointer. Above, it stops at
    // the bar's edge: a window that opens over the bar takes the pointer from
    // the clock for a moment, which closes the popup again.
    readonly property int room: shadow.reach
    readonly property int roomAbove: Style.lift
    anchor.window: bar
    anchor.rect.x: (target ? Math.min(bar.width - box.width - Style.edge, Math.max(Style.edge, target.mapToItem(null, target.width / 2, 0).x - box.width / 2)) : 0) - room
    anchor.rect.y: bar.height
    anchor.adjustment: PopupAdjustment.None
    implicitWidth: box.width + 2 * room
    implicitHeight: box.height + roomAbove + room
    mask: Region { item: box }
    color: "transparent"
    visible: shown || box.opacity > 0

    Timer {
        id: delay
        interval: 250
        onTriggered: root.shown = true
    }

    // time to cross the gap between the clock and the popup
    Timer {
        id: leave
        interval: 250
        onTriggered: {
            if (!root.inside && !root.pinned)
                root.shown = false;
        }
    }

    Rectangle {
        id: box

        x: root.room
        y: root.roomAbove
        width: 8 * root.cell + 2 * root.pad
        height: content.height + 2 * root.pad
        radius: Style.radius
        color: Style.surface
        border.color: Style.outline
        border.width: 1
        opacity: root.shown ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
        transform: Translate {
            y: root.shown ? 0 : -8
            Behavior on y { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
        }

        Shadow {
            id: shadow
            depth: 2
        }

        // A handler, not a MouseArea: it keeps seeing the pointer while it is
        // over the buttons and dates inside, so using them does not close the popup.
        HoverHandler {
            onHoveredChanged: {
                root.inside = hovered;
                if (hovered)
                    leave.stop();
                else
                    leave.restart();
            }
        }

        WheelHandler {
            onWheel: wheel => root.offset += wheel.angleDelta.y > 0 ? -1 : 1
        }

        Column {
            id: content

            x: root.pad
            y: root.pad
            width: parent.width - 2 * root.pad
            spacing: 16

            // ---- today ----
            Item {
                width: parent.width
                height: 58

                Text {
                    id: dayNumber
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.focus.getDate()
                    color: Theme.text
                    font.family: Theme.font
                    font.pixelSize: 52
                    font.weight: Font.Light
                }

                Column {
                    anchors.left: dayNumber.right
                    anchors.leftMargin: 14
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 2

                    Text {
                        text: root.dayNames[root.focus.getDay()]
                        color: Theme.text
                        font.family: Theme.font
                        font.pixelSize: Theme.fontSize + 2
                    }

                    Text {
                        text: root.monthNames[root.focus.getMonth()] + " " + root.focus.getFullYear()
                        color: Theme.dim
                        font.family: Theme.font
                        font.pixelSize: Theme.fontSize - 2
                    }
                }

                Column {
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 2

                    Text {
                        anchors.right: parent.right
                        text: "week " + root.isoWeek(root.focus)
                        color: Theme.dim
                        font.family: Theme.font
                        font.pixelSize: Theme.fontSize - 3
                    }

                    Text {
                        anchors.right: parent.right
                        text: root.distance !== "" ? root.distance : "day " + root.dayOfYear(root.focus)
                        color: Theme.dim
                        font.family: Theme.font
                        font.pixelSize: Theme.fontSize - 3
                    }
                }
            }

            Rectangle {
                width: parent.width
                height: 1
                color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.12)
            }

            // ---- month ----
            Column {
                width: parent.width
                spacing: 6

                Item {
                    width: parent.width
                    height: 28

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: root.monthNames[root.month.getMonth()] + " " + root.month.getFullYear()
                        color: Theme.text
                        font.family: Theme.font
                        font.pixelSize: Theme.fontSize
                    }

                    Row {
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 4

                        Repeater {
                            model: [
                                { label: "today", step: 0 },
                                { label: String.fromCodePoint(0xF0141), step: -1 },   // chevron left
                                { label: String.fromCodePoint(0xF0142), step: 1 }     // chevron right
                            ]

                            Rectangle {
                                id: nav

                                required property var modelData

                                visible: modelData.step !== 0 || root.offset !== 0 || root.selected !== null
                                width: Math.max(28, navLabel.implicitWidth + 14)
                                height: 28
                                radius: Style.pill(height)
                                color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, navArea.containsMouse ? 0.14 : 0.06)
                                Behavior on color { ColorAnimation { duration: 120 } }

                                Text {
                                    id: navLabel
                                    anchors.centerIn: parent
                                    text: nav.modelData.label
                                    color: Theme.text
                                    font.family: Theme.font
                                    font.pixelSize: nav.modelData.step === 0 ? Theme.fontSize - 4 : Theme.fontSize + 2
                                }

                                MouseArea {
                                    id: navArea
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        if (nav.modelData.step === 0) {
                                            root.offset = 0;
                                            root.selected = null;
                                        } else {
                                            root.offset += nav.modelData.step;
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                // weekday names
                Row {
                    Repeater {
                        model: ["", "Mo", "Tu", "We", "Th", "Fr", "Sa", "Su"]

                        Text {
                            required property string modelData
                            required property int index

                            width: root.cell
                            height: 24
                            horizontalAlignment: Text.AlignHCenter
                            verticalAlignment: Text.AlignVCenter
                            text: modelData
                            color: Theme.dim
                            opacity: index >= 6 ? 0.65 : 1
                            font.family: Theme.font
                            font.pixelSize: Theme.fontSize - 4
                        }
                    }
                }

                Repeater {
                    model: root.weeks

                    Row {
                        id: weekRow

                        required property var modelData

                        Text {
                            width: root.cell
                            height: root.cell - 4
                            horizontalAlignment: Text.AlignHCenter
                            verticalAlignment: Text.AlignVCenter
                            text: weekRow.modelData.week
                            color: Theme.dim
                            opacity: 0.55
                            font.family: Theme.font
                            font.pixelSize: Theme.fontSize - 5
                        }

                        Repeater {
                            model: weekRow.modelData.days

                            Item {
                                id: day

                                required property var modelData
                                required property int index
                                readonly property bool isToday: root.sameDay(modelData, root.today)
                                readonly property bool inMonth: modelData.getMonth() === root.month.getMonth()
                                readonly property bool isSelected: root.selected !== null && root.sameDay(modelData, root.selected)

                                width: root.cell
                                height: root.cell - 4

                                Rectangle {
                                    anchors.centerIn: parent
                                    width: 30
                                    height: 30
                                    radius: Style.pill(height)
                                    color: day.isToday ? Theme.text : Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, dayArea.containsMouse ? 0.12 : 0)
                                    border.color: Theme.text
                                    border.width: day.isSelected && !day.isToday ? 1 : 0
                                }

                                // a selected today: a ring around the filled marker
                                Rectangle {
                                    anchors.centerIn: parent
                                    width: 36
                                    height: 36
                                    radius: Style.pill(height)
                                    color: "transparent"
                                    border.color: Theme.text
                                    border.width: 1
                                    visible: day.isSelected && day.isToday
                                }

                                Row {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    y: parent.height - 9
                                    spacing: 2

                                    Repeater {
                                        model: Math.min(3, root.busy[root.iso(day.modelData)] ?? 0)

                                        Rectangle {
                                            width: Style.soft ? 4 : 3
                                            height: width
                                            radius: Style.pill(height)
                                            color: day.isToday ? Theme.base : Theme.text
                                            opacity: day.isToday ? 0.9 : day.inMonth ? 0.55 : 0.2
                                        }
                                    }
                                }

                                MouseArea {
                                    id: dayArea
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.pick(day.modelData)
                                }

                                Text {
                                    anchors.centerIn: parent
                                    anchors.verticalCenterOffset: -2
                                    text: day.modelData.getDate()
                                    color: day.isToday ? Theme.base : Theme.text
                                    opacity: day.isToday ? 1 : !day.inMonth ? 0.25 : day.index >= 5 ? 0.6 : 1
                                    font.family: Theme.font
                                    font.pixelSize: Theme.fontSize - 2
                                    font.bold: day.isToday
                                }
                            }
                        }
                    }
                }
            }

            Rectangle {
                width: parent.width
                height: 1
                color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.12)
            }

            // ---- my events on the day in the header ----
            Column {
                width: parent.width
                spacing: 8

                // the day on the left, and a quiet link to the calendar app on the right
                Item {
                    width: parent.width
                    height: dayHeading.implicitHeight

                    Text {
                        id: dayHeading
                        text: root.selected ? root.dayNames[root.focus.getDay()] + " " + root.focus.getDate() + " " + root.monthNames[root.focus.getMonth()] : "Today"
                        color: Theme.dim
                        font.family: Theme.font
                        font.pixelSize: Theme.fontSize - 4
                    }

                    Text {
                        anchors.right: parent.right
                        text: "Open calendar ↗"
                        color: openArea.containsMouse ? Theme.text : Theme.dim
                        font: dayHeading.font
                        Behavior on color { ColorAnimation { duration: 120 } }

                        MouseArea {
                            id: openArea
                            anchors.fill: parent
                            anchors.margins: -6
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.openCalendar()
                        }
                    }
                }

                Text {
                    visible: root.dayEvents.length === 0
                    text: root.agendaProblem !== "" ? root.agendaProblem : "no events"
                    color: Theme.dim
                    opacity: 0.7
                    font.family: Theme.font
                    font.pixelSize: Theme.fontSize - 3
                }

                Repeater {
                    model: root.dayEvents

                    Item {
                        id: entry

                        required property var modelData

                        width: content.width
                        height: Math.max(entryText.height, 20)

                        Text {
                            width: 56
                            text: entry.modelData.time ?? "all day"
                            color: Theme.dim
                            font.family: Theme.font
                            font.pixelSize: Theme.fontSize - 3
                        }

                        Rectangle {
                            x: 62
                            width: 3
                            height: parent.height
                            radius: Style.pill(width)
                            color: entry.modelData.colour || Theme.border
                        }

                        Column {
                            id: entryText
                            x: 74
                            width: parent.width - 74

                            Text {
                                width: parent.width
                                text: entry.modelData.title
                                textFormat: Text.PlainText
                                wrapMode: Text.WordWrap
                                maximumLineCount: 2
                                elide: Text.ElideRight
                                color: Theme.text
                                font.family: Theme.font
                                font.pixelSize: Theme.fontSize - 3
                            }

                            Text {
                                visible: text !== ""
                                width: parent.width
                                text: [entry.modelData.until ? "until " + entry.modelData.until : "", entry.modelData.location.split("\n")[0]].filter(part => part !== "").join("  ·  ")
                                textFormat: Text.PlainText
                                elide: Text.ElideRight
                                color: Theme.dim
                                font.family: Theme.font
                                font.pixelSize: Theme.fontSize - 5
                            }
                        }
                    }
                }
            }

            Rectangle {
                width: parent.width
                height: 1
                color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.12)
            }

            // ---- on this day ----
            Column {
                width: parent.width
                spacing: 10

                Text {
                    text: root.selected && root.otherDay ? "On " + root.selected.getDate() + " " + root.monthNames[root.selected.getMonth()] : "On this day"
                    color: Theme.dim
                    font.family: Theme.font
                    font.pixelSize: Theme.fontSize - 4
                }

                Text {
                    visible: root.events.length === 0
                    text: root.otherDay && root.fetching ? "fetching" : "nothing fetched (offline?)"
                    color: Theme.dim
                    opacity: 0.7
                    font.family: Theme.font
                    font.pixelSize: Theme.fontSize - 3
                }

                Repeater {
                    model: root.events

                    Item {
                        id: event

                        required property var modelData

                        width: content.width
                        height: eventText.implicitHeight

                        Text {
                            width: 44
                            text: event.modelData.year
                            color: Theme.dim
                            font.family: Theme.font
                            font.pixelSize: Theme.fontSize - 3
                        }

                        Text {
                            id: eventText
                            x: 52
                            width: parent.width - 52
                            text: event.modelData.text
                            textFormat: Text.PlainText
                            wrapMode: Text.WordWrap
                            lineHeight: 1.15
                            color: Theme.text
                            font.family: Theme.font
                            font.pixelSize: Theme.fontSize - 3
                        }
                    }
                }
            }
        }
    }
}
