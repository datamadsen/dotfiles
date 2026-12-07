import QtQuick

// The battery in detail, from the facts battery.py prints: charge and health
// as meters, the draw over the last hours as a small chart, what the machine
// used while you were away, and the recent sleeps.
// It hangs under the battery icon when the bar shows one; the Battery row of
// the system panel opens it at the bar's right end.
BarPopup {
    id: root

    // the battery module, set when it loads: it is there even while its icon is hidden
    property Item home: null
    readonly property var bat: (target ?? home)?.info?.battery ?? null
    readonly property var drawn: (bat?.draw ?? []).filter(v => v !== null)
    readonly property int sleepRows: 6

    panelWidth: 500

    component Rule: Rectangle {
        width: parent.width
        height: 1
        color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.12)
    }

    component Heading: Text {
        color: Theme.dim
        font.family: Theme.font
        font.pixelSize: Theme.fontSize - 4
    }

    // one away or sleep period: how long, what it cost, when
    component Period: Item {
        id: period

        required property var modelData

        width: parent.width
        height: periodLength.implicitHeight

        Text {
            visible: period.modelData.label !== ""
            text: period.modelData.label
            color: Theme.dim
            font.family: Theme.font
            font.pixelSize: Theme.fontSize - 3
        }

        Text {
            id: periodLength
            width: period.modelData.label !== "" ? 150 : 62
            horizontalAlignment: period.modelData.label !== "" ? Text.AlignRight : Text.AlignLeft
            text: period.modelData.duration
            color: Theme.text
            font.family: Theme.font
            font.pixelSize: Theme.fontSize - 3
        }

        Text {
            x: periodLength.width + 16
            text: period.modelData.on_charger ? "on charger" : period.modelData.wh.toFixed(1) + " Wh   " + period.modelData.pct + "%   " + period.modelData.w.toFixed(1) + " W"
            color: period.modelData.on_charger ? Theme.dim : Theme.text
            font.family: Theme.font
            font.pixelSize: Theme.fontSize - 3
        }

        Text {
            anchors.right: parent.right
            anchors.baseline: periodLength.baseline
            text: period.modelData.when + (period.modelData.note ? "  ·  " + period.modelData.note : "")
            color: Theme.dim
            opacity: 0.8
            font.family: Theme.font
            font.pixelSize: Theme.fontSize - 5
        }
    }

    // ---- now ----
    Item {
        width: parent.width
        height: 58

        Text {
            id: percent
            anchors.verticalCenter: parent.verticalCenter
            text: (root.bat?.percent ?? 0) + "%"
            color: Theme.text
            font.family: Theme.font
            font.pixelSize: 48
            font.weight: Font.Light
        }

        Column {
            anchors.left: percent.right
            anchors.leftMargin: 16
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            spacing: 2

            Text {
                text: (root.bat?.icon ? root.bat.icon + "  " : "") + (root.bat?.state ?? "")
                color: Theme.text
                font.family: Theme.font
                font.pixelSize: Theme.fontSize + 2
            }

            Text {
                width: parent.width
                text: {
                    const b = root.bat;
                    if (!b)
                        return "";
                    return [b.time, b.charging || b.discharging ? b.watts.toFixed(1) + " W" : "", b.now_wh.toFixed(1) + " Wh"].filter(s => s !== "").join("  ·  ");
                }
                elide: Text.ElideRight
                color: Theme.dim
                font.family: Theme.font
                font.pixelSize: Theme.fontSize - 2
            }
        }
    }

    Rule {}

    // ---- charge and health ----
    Column {
        width: parent.width
        spacing: 12

        Repeater {
            model: root.bat ? [
                { name: "charge", part: root.bat.full_wh > 0 ? root.bat.now_wh / root.bat.full_wh : 0, detail: root.bat.now_wh.toFixed(1) + " / " + root.bat.full_wh.toFixed(1) + " Wh" },
                { name: "health", part: root.bat.design_wh > 0 ? root.bat.full_wh / root.bat.design_wh : 0, detail: root.bat.full_wh.toFixed(1) + " / " + root.bat.design_wh.toFixed(1) + " Wh design" + (root.bat.cycles ? "  ·  " + root.bat.cycles + " cycles" : "") }
            ] : []

            Column {
                id: meter

                required property var modelData

                width: parent.width
                spacing: 6

                Item {
                    width: parent.width
                    height: meterName.implicitHeight

                    Text {
                        id: meterName
                        text: meter.modelData.name
                        color: Theme.text
                        font.family: Theme.font
                        font.pixelSize: Theme.fontSize - 3
                    }

                    Text {
                        anchors.right: meterPart.left
                        anchors.rightMargin: 12
                        text: meter.modelData.detail
                        color: Theme.dim
                        font.family: Theme.font
                        font.pixelSize: Theme.fontSize - 3
                    }

                    Text {
                        id: meterPart
                        anchors.right: parent.right
                        width: 44
                        horizontalAlignment: Text.AlignRight
                        text: Math.round(meter.modelData.part * 100) + "%"
                        color: Theme.text
                        font.family: Theme.font
                        font.pixelSize: Theme.fontSize - 3
                    }
                }

                Rectangle {
                    width: parent.width
                    height: Style.track
                    radius: Style.pill(height)
                    color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.12)

                    Rectangle {
                        width: parent.width * Math.min(1, meter.modelData.part)
                        height: parent.height
                        radius: parent.radius
                        color: Theme.text
                        Behavior on width { NumberAnimation { duration: 300; easing.type: Easing.OutCubic } }
                    }
                }
            }
        }
    }

    Rule {}

    // ---- draw over the last hours ----
    Column {
        width: parent.width
        spacing: 10

        Item {
            width: parent.width
            height: drawHeading.implicitHeight

            Heading {
                id: drawHeading
                text: "Draw  ·  last " + (root.bat?.draw_hours ?? 2) + " h"
            }

            Heading {
                anchors.right: parent.right
                text: root.drawn.length
                    ? "min " + Math.min(...root.drawn).toFixed(1) + "  avg " + (root.drawn.reduce((a, b) => a + b, 0) / root.drawn.length).toFixed(1) + "  max " + Math.max(...root.drawn).toFixed(1) + " W"
                    : "not on battery in that time"
            }
        }

        Row {
            id: chart

            width: parent.width
            height: 44
            spacing: 2

            Repeater {
                model: root.bat?.draw ?? []

                Item {
                    id: slot

                    required property var modelData   // watts, or null when not on battery

                    width: (chart.width - chart.spacing * ((root.bat?.draw.length ?? 1) - 1)) / Math.max(1, root.bat?.draw.length ?? 1)
                    height: chart.height

                    Rectangle {
                        anchors.bottom: parent.bottom
                        width: parent.width
                        height: slot.modelData === null ? 1 : Math.max(2, Math.min(1, slot.modelData / (root.bat?.draw_max ?? 30)) * parent.height)
                        radius: Style.soft ? Math.min(2, height / 2) : 0
                        color: Theme.text
                        opacity: slot.modelData === null ? 0.15 : 0.85
                    }
                }
            }
        }
    }

    Rule {}

    // ---- away ----
    Column {
        width: parent.width
        spacing: 8

        Heading {
            text: "Away"
        }

        Heading {
            visible: (root.bat?.away ?? []).length === 0
            opacity: 0.7
            text: "no away periods recorded yet"
        }

        Repeater {
            model: root.bat?.away ?? []

            Period {}
        }
    }

    Rule {}

    // ---- sleep ----
    Column {
        width: parent.width
        spacing: 8

        Heading {
            text: "Sleep"
        }

        Heading {
            visible: (root.bat?.sleep ?? []).length === 0
            opacity: 0.7
            text: "no sleeps recorded yet"
        }

        Repeater {
            model: (root.bat?.sleep ?? []).slice(0, root.sleepRows)

            Period {}
        }
    }
}
