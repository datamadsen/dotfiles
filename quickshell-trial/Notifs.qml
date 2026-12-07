pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Services.Notifications

// The notification daemon of the trial bar: applications send their
// notifications here. Each one pops up as a toast for a few seconds and then
// waits in the panel under the bell until it is dismissed.
// Only one program can hold that role, so mako has to be stopped while the
// trial runs (the trial script does that).
Singleton {
    id: root

    property bool dnd: false          // do not disturb: nothing pops up, except critical ones
    property var toasts: []           // the notifications on screen right now, newest first
    property var times: ({})          // id -> when it arrived (ms)
    property double now: Date.now()
    property bool listOpen: false     // the panel is showing

    // everything not dismissed yet, newest first
    readonly property var list: [...server.trackedNotifications.values].reverse()
    readonly property int count: list.length

    signal panelRequested()

    function drop(note) {
        toasts = toasts.filter(t => t !== note);
    }

    function clear() {
        for (const note of [...server.trackedNotifications.values])
            note.dismiss();
    }

    // the notification's default action, if it has one, then gone
    function open(note) {
        const action = note.actions.find(a => a.identifier === "default");
        if (action)
            action.invoke();
        if (note.tracked)
            note.dismiss();
    }

    function age(note) {
        const at = times[note?.id];
        if (!at)
            return "";
        const minutes = Math.floor((now - at) / 60000);
        if (minutes < 1)
            return "now";
        if (minutes < 60)
            return minutes + " min";
        return Qt.formatDateTime(new Date(at), new Date(at).toDateString() === new Date(now).toDateString() ? "HH:mm" : "d MMM HH:mm");
    }

    // its picture: an image it sent along, else its application's icon
    function icon(note) {
        if (!note)
            return "";
        if (note.image)
            return note.image.startsWith("/") ? "file://" + note.image : note.image;
        let name = note.appIcon;
        if (!name && note.desktopEntry)
            name = DesktopEntries.applications.values.find(a => a.id === note.desktopEntry)?.icon ?? "";
        if (!name)
            return "";
        if (name.startsWith("/"))
            return "file://" + name;
        if (name.includes("://"))
            return name;
        return Quickshell.iconPath(name, true);
    }

    NotificationServer {
        id: server

        keepOnReload: true
        bodySupported: true
        bodyMarkupSupported: true
        actionsSupported: true
        imageSupported: true

        onNotification: note => {
            note.tracked = true;
            const times = root.times;
            times[note.id] = Date.now();
            root.times = times;
            root.now = Date.now();
            note.closed.connect(() => root.drop(note));
            if (!root.dnd || note.urgency === NotificationUrgency.Critical)
                root.toasts = [note].concat(root.toasts.filter(t => t !== note)).slice(0, 4);
        }
    }

    Timer {
        interval: 30000
        running: root.count > 0
        repeat: true
        onTriggered: root.now = Date.now()
    }
}
