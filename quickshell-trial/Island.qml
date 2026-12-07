import QtQuick

// One piece of a floating bar: the workspaces, the window title and the
// modules each sit on an island of their own. Not there for a bar that is a strip.
Rectangle {
    visible: Style.floatingBar
    radius: Style.pill(height)
    color: Style.surface
    border.color: Style.outline
    border.width: 1
}
