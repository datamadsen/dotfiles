import QtQuick

// Scrolling a list by wheel, touchpad or trackball, at a speed that suits a
// panel. Put it inside the ListView or Flickable, which should have
// "interactive: false": the view's own scrolling takes small steps and then
// drags to a halt.
//
// A touchpad or a trackball says how far in pixels, a wheel how many notches.
// Hyprland hands the touchpad's on at well under half
// (input.touchpad.scroll_factor), which suits a page of text and is far too
// little here: so it is multiplied up, and more the faster the fingers go.
MouseArea {
    id: root

    required property Flickable view
    property real notch: 120   // how far one notch of a wheel goes
    property real goal: 0      // where a turn of the wheel is heading

    function scrollBy(distance, glide) {
        const top = view.originY, bottom = Math.max(top, top + view.contentHeight - view.height);
        const from = slide.running ? goal : view.contentY;
        goal = Math.max(top, Math.min(bottom, from + distance));
        slide.stop();
        if (glide) {
            slide.to = goal;
            slide.start();
        } else {
            view.contentY = goal;
        }
    }

    function stop() {
        slide.stop();
    }

    parent: view       // over the view, not inside what scrolls
    anchors.fill: parent
    z: 1
    acceptedButtons: Qt.NoButton

    onWheel: wheel => {
        const d = wheel.pixelDelta.y;
        if (d !== 0)
            scrollBy(-d * (4 + Math.min(6, Math.abs(d) / 6)), false);
        else
            scrollBy(-wheel.angleDelta.y / 120 * notch, true);
    }

    NumberAnimation {
        id: slide
        target: root.view
        property: "contentY"
        duration: 160
        easing.type: Easing.OutCubic
    }
}
