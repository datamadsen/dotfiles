import QtQuick
import Quickshell

// Tooltip popup shared by all modules on one bar. It renders the Pango markup
// the waybar scripts already produce, and stays live while it is open.
PopupWindow {
    id: root

    required property var bar
    property Item target: null
    property bool shown: false
    readonly property string body: target?.tooltip ?? ""

    function show(item) {
        target = item;
        delay.restart();
    }

    function hide(item) {
        if (target !== item)
            return;
        delay.stop();
        shown = false;
    }

    // Pango markup -> the HTML subset Qt understands
    function html(s) {
        return '<div style="white-space: pre;">' + s
            .replace(/<\/?tt>/g, "")
            .replace(/<span alpha='50%'>/g, '<span style="color: ' + Theme.dim + ';">')
            .replace(/<span foreground='(#[0-9a-fA-F]+)'>/g, '<span style="color: $1;">')
            + '</div>';
    }

    anchor.window: bar
    anchor.rect.x: target ? target.mapToItem(null, target.width / 2, 0).x - implicitWidth / 2 : 0
    // Room around the panel for its shadow (see CalendarPopup for why not above).
    readonly property int room: shadow.reach
    anchor.rect.y: bar.height
    implicitWidth: box.implicitWidth + 2 * room
    implicitHeight: box.implicitHeight + Style.lift + room
    mask: Region { item: box }
    color: "transparent"
    visible: body !== "" && (shown || box.opacity > 0)

    Timer {
        id: delay
        interval: 350
        onTriggered: root.shown = true
    }

    Rectangle {
        id: box
        x: root.room
        y: Style.lift
        implicitWidth: label.implicitWidth + 24
        implicitHeight: label.implicitHeight + 20
        radius: Style.radiusMid
        color: Style.surface
        border.color: Style.outline
        border.width: 1
        opacity: root.shown ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 120 } }

        Shadow {
            id: shadow
            depth: 1
        }

        Text {
            id: label
            x: 12
            y: 10
            text: root.html(root.body)
            textFormat: Text.RichText
            color: Theme.text
            font.family: Theme.font
            font.pixelSize: Theme.fontSize - 2
        }
    }
}
