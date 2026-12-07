import QtQuick
import QtQuick.Shapes

// A Rectangle whose corners follow the style: rounded, or (in a style with
// cut corners) sliced off straight, the radius being the size of the cut.
// Use it like a Rectangle: color, radius, border.
Item {
    id: root

    property color color: "white"
    property real radius: 0
    property alias border: plain.border

    readonly property bool cut: Style.cut && radius > 0

    Rectangle {
        id: plain
        anchors.fill: parent
        visible: !root.cut
        color: root.color
        radius: root.radius
        // no outline unless a width is asked for (a Rectangle's pen starts at 1,
        // which the cut shape below would draw)
        border.width: 0
    }

    Loader {
        anchors.fill: parent
        active: root.cut

        sourceComponent: Shape {
            // the line sits inside the edge, as a Rectangle's border does
            readonly property real line: plain.border.width
            preferredRendererType: Shape.CurveRenderer

            ShapePath {
                fillColor: root.color
                strokeColor: line > 0 ? plain.border.color : "transparent"
                strokeWidth: line > 0 ? line : -1
                joinStyle: ShapePath.MiterJoin

                PathRectangle {
                    x: line / 2
                    y: line / 2
                    width: root.width - line
                    height: root.height - line
                    radius: Math.min(root.radius, Math.min(width, height) / 2)
                    bevel: true
                }
            }
        }
    }
}
