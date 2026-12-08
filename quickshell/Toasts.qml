import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Services.Notifications

// New notifications, stacked under the bar's right end. Each leaves by itself
// after a few seconds (critical ones stay) and waits in the panel under the
// bell; the pointer over one keeps it. Right click puts it away at once.
PanelWindow {
    id: root

    readonly property int room: 48   // for the shadows; the mask keeps it from catching clicks

    screen: Desk.screen
    anchors {
        top: true
        right: true
    }
    exclusionMode: ExclusionMode.Normal
    exclusiveZone: 0
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "quickshell:toasts"
    implicitWidth: 400 + room + Style.edge
    implicitHeight: Math.max(1, stack.height + room + Style.lift)
    color: "transparent"
    visible: Notifs.toasts.length > 0 && !Notifs.listOpen
    mask: Region { item: stack }

    Column {
        id: stack

        x: root.room
        y: Style.lift
        width: 400
        spacing: 10

        Repeater {
            model: Notifs.toasts

            NotificationCard {
                id: card

                required property var modelData

                note: modelData
                width: stack.width
                onDismissed: Notifs.drop(note)

                Shadow {
                    depth: 2
                }

                NumberAnimation on opacity {
                    from: 0
                    to: 1
                    duration: 160
                    easing.type: Easing.OutCubic
                }

                Timer {
                    // the sender's own wish (in milliseconds) within reason: a
                    // passing note of a key press may be short; else six seconds
                    interval: card.note && card.note.expireTimeout > 0 ? Math.min(15000, Math.max(700, card.note.expireTimeout)) : 6000
                    running: !card.critical && !card.hovered
                    onTriggered: {
                        const note = card.note;
                        Notifs.drop(note);
                        // one that asked not to be kept
                        if (note?.transient && note.tracked)
                            note.expire();
                    }
                }
            }
        }
    }
}
