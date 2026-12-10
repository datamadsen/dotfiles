import QtQuick
import QtQuick.Effects

// The shadow that lifts a panel off whatever is behind it. Put it inside the
// panel: it fills its parent and draws behind it. Two layers, as from a light
// above the screen: a tight one where the panel would touch the surface below
// and a wide soft one further down.
//   depth  1 tooltips and cards, 2 popups, 3 the big panels
// The window needs room around the panel for it: see reach.
Item {
    id: root

    property real depth: 2
    Behavior on depth { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
    // how far the shadow can reach past the panel, in pixels
    readonly property real reach: 24 * depth

    // dark themes need a strong shadow to show at all; light ones a soft, tinted one
    readonly property color tint: Theme.dark ? "#000000" : Qt.darker(Theme.text, 2.2)
    // rounder shapes get a gentler shadow
    readonly property real strength: (Theme.dark ? 1 : 0.6) * (Style.soft ? 0.8 : 1)
    // follows the corners of the panel it is in
    // (under cut corners a tighter curve, so that it stays behind the cut)
    property real radius: (parent && parent.radius !== undefined ? parent.radius : 0) * (Style.cut ? 0.5 : 1)

    anchors.fill: parent
    z: -1

    RectangularShadow {
        anchors.fill: parent
        offset: Qt.vector2d(0, 5 * root.depth)
        blur: 18 * root.depth
        radius: root.radius
        color: Qt.rgba(root.tint.r, root.tint.g, root.tint.b, 0.5 * root.strength)
    }

    RectangularShadow {
        anchors.fill: parent
        offset: Qt.vector2d(0, 1.5 * root.depth)
        blur: 4 * root.depth
        radius: root.radius
        color: Qt.rgba(root.tint.r, root.tint.g, root.tint.b, 0.4 * root.strength)
    }
}
