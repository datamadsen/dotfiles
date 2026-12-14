import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland

// The desktop shell: bar, panels, launcher, notifications, lock screen.
// Hyprland starts it (hyprland.lua) and drives it over IPC.
ShellRoot {
    id: shell

    signal peekRequested(int ws)   // 0 closes it
    signal peekStepped(int by)     // Super-Tab: on (1) or back (-1) along the workspaces
    signal peekCommitted()         // Super let go: to the workspace shown

    // While Alt is held (hyprland.lua tells): the workspaces show the number
    // Alt goes to them with.
    IpcHandler {
        target: "numbers"

        function on(): void {
            Desk.numbersShown = true;
        }

        function off(): void {
            Desk.numbersShown = false;
        }
    }

    // quickshell ipc -p <this dir> call peek open 4
    IpcHandler {
        target: "peek"

        function open(ws: int): void {
            shell.peekRequested(ws);
        }

        function close(): void {
            shell.peekRequested(0);
        }

        function next(): void {
            shell.peekStepped(1);
        }

        function prev(): void {
            shell.peekStepped(-1);
        }

        function commit(): void {
            shell.peekCommitted();
        }
    }

    signal powerRequested()

    Toasts {}

    Osd {}

    IpcHandler {
        target: "notifications"

        function toggle(): void {
            Notifs.panelRequested();
        }

        function dnd(): void {
            Notifs.dnd = !Notifs.dnd;
        }

        function dndState(): string {
            return Notifs.dnd ? "true" : "false";
        }

        function clear(): void {
            Notifs.clear();
        }
    }

    IpcHandler {
        target: "battery"

        function toggle(): void {
            Desk.batteryRequested();
        }
    }

    IpcHandler {
        target: "power"

        function toggle(): void {
            shell.powerRequested();
        }
    }

    Switcher {}

    Overview {}

    ShowDesktop {}

    Launcher {}

    ThemePicker {}
    WallpaperPicker {}
    Store {}

    Clipboard {}

    Emoji {}
    Screenshot {}
    Swap {}

    Lock {}

    Variants {
        model: Quickshell.screens

        PanelWindow {
            id: bar

            required property var modelData
            readonly property string title: {
                const top = ToplevelManager.activeToplevel;
                let t = top?.activated ? (top.title ?? "") : "";
                const rewrite = (BarConfig.cfg["hyprland/window"] ?? {}).rewrite ?? {};
                for (const pattern in rewrite) {
                    const re = new RegExp("^" + pattern + "$");
                    if (re.test(t))
                        return t.replace(re, rewrite[pattern]);
                }
                return t;
            }

            // The scratch (special) workspace lies over the others when it is
            // out: Hyprland tells when it comes and goes, per monitor.
            readonly property var monitor: Hyprland.monitorFor(modelData)
            property string special: monitor?.lastIpcObject?.specialWorkspace?.name ?? ""
            readonly property bool scratchOut: special === "special:scratch"

            Connections {
                target: Hyprland

                function onRawEvent(event) {
                    if (event.name !== "activespecial")
                        return;
                    const cut = event.data.lastIndexOf(",");
                    if (event.data.slice(cut + 1) === bar.monitor?.name)
                        bar.special = event.data.slice(0, cut);
                }
            }

            screen: modelData
            anchors {
                top: true
                left: true
                right: true
            }
            // A strip along the top, or (in a style with a floating bar) three
            // islands with the wallpaper showing around them.
            readonly property int inset: Style.inset                    // room above and beside a floating bar
            readonly property int strip: Style.barStrip                 // the height of the bar itself
            implicitHeight: strip + inset
            color: Style.floatingBar ? "transparent" : Theme.base

            Island {
                x: bar.inset
                y: bar.inset
                width: switcher.width + 22
                height: bar.strip
            }

            Workspaces {
                id: switcher
                x: Style.floatingBar ? bar.inset + 11 : 7
                y: bar.inset
                height: bar.strip
                screen: bar.screen
                peek: peekPopup
            }

            // The window title sits in the middle of the screen, and has all
            // the room between the workspaces and the modules: a title
            // long enough to look lopsided there (less than half the room on
            // one side as on the other) sits midway between the two instead,
            // and only one too long for the room is cut short.
            readonly property int titlePad: 22                          // around the title, inside its island
            readonly property int titleGap: Math.max(bar.inset, 8)      // between its island and the others
            readonly property real titleFrom: (Style.floatingBar ? bar.inset + switcher.width + 22 : switcher.x + switcher.width) + titleGap + titlePad
            readonly property real titleTo: (Style.floatingBar ? bar.width - bar.inset - (modules.width + 15 + bar.startRoom) : modules.x) - titleGap - titlePad

            Island {
                visible: Style.floatingBar && (bar.title !== "" || bar.scratchOut)
                x: center.x - bar.titlePad
                y: bar.inset
                width: center.width + 2 * bar.titlePad
                height: bar.strip
            }

            Center {
                id: center
                readonly property real middle: (bar.width - width) / 2
                readonly property real before: middle - bar.titleFrom               // the room on each side of it there
                readonly property real after: bar.titleTo - middle - width
                x: Math.round(Math.min(before, after) >= Math.max(before, after) / 2 ? middle : (bar.titleFrom + bar.titleTo - width) / 2)
                y: bar.inset
                maxWidth: Math.max(0, bar.titleTo - bar.titleFrom)
                height: bar.strip
                title: bar.title
                scratch: bar.scratchOut
                popup: layoutPanel
            }

            Island {
                anchors.right: parent.right
                anchors.rightMargin: bar.inset
                y: bar.inset
                width: modules.width + 15 + bar.startRoom
                height: bar.strip
            }

            // The start button ends the bar, in the corner of the screen; the
            // modules keep clear of it, a faint line between them.
            readonly property int startRoom: Style.startWidth + 9

            Start {
                anchors.right: parent.right
                anchors.rightMargin: Style.startGap
                y: bar.inset
                width: Style.startWidth
                height: bar.strip
                popup: tip
            }

            Rectangle {
                anchors.right: parent.right
                anchors.rightMargin: Style.startGap + Style.startWidth
                y: bar.inset + (bar.strip - height) / 2
                width: 1
                height: 14
                color: Theme.text
                opacity: 0.16
            }

            // "custom/notification" in bar.jsonc only marks where the bell goes;
            // the bar keeps the notifications itself (Notifs.qml).
            readonly property int bellAt: BarConfig.rightModules.indexOf("custom/notification")
            // (left out by name too: while the config loads bellAt is -1)
            readonly property var modulesBeforeBell: bellAt < 0 ? [] : BarConfig.rightModules.slice(0, bellAt)
            readonly property var modulesAfterBell: BarConfig.rightModules.slice(bellAt + 1).filter(n => n !== "custom/notification")

            readonly property var panels: ({ "custom/clock": calendar, "custom/hostname": systemPanel, "custom/battery": batteryPopup, "tip": tip })

            // Which of the modules a panel hangs under: the part of the bar
            // that is in use is marked, the way the active workspace is. It
            // slides along when the pointer goes from one module to the next.
            readonly property var openPanel: [calendar, systemPanel, batteryPopup, notificationPanel]
                .find(p => p.shown && p.target && p.target.parent === modules) ?? null
            property Item markedModule: null
            onOpenPanelChanged: {
                if (openPanel)
                    markedModule = openPanel.target;
            }

            Box {
                readonly property Item at: bar.markedModule
                readonly property int pad: 8

                visible: opacity > 0
                x: modules.x + (at?.x ?? 0) - pad
                width: (at?.width ?? 0) + 2 * pad
                y: bar.inset + (Style.soft ? (bar.strip - height) / 2 : bar.strip - 5 - height)
                height: Style.soft ? 24 : 2
                radius: Style.pill(height)
                color: Style.soft ? Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.16) : Theme.text
                opacity: bar.openPanel ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: 150 } }
                Behavior on x { enabled: bar.openPanel !== null; NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
                Behavior on width { enabled: bar.openPanel !== null; NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
            }

            Row {
                id: modules
                anchors.right: parent.right
                anchors.rightMargin: Style.startGap + bar.startRoom
                y: bar.inset
                height: bar.strip
                spacing: 13

                Repeater {
                    model: bar.modulesBeforeBell

                    BarModule {
                        panels: bar.panels
                        height: parent.height
                    }
                }

                // only there when something is waiting or do-not-disturb is on;
                // right click switches do-not-disturb
                Item {
                    id: bell

                    visible: Notifs.count > 0 || Notifs.dnd
                    width: bellIcon.implicitWidth
                    height: parent.height

                    Text {
                        id: bellIcon
                        anchors.centerIn: parent
                        text: String.fromCodePoint(Notifs.dnd ? 0xF009B : 0xF116B)
                        color: Notifs.count > 0 && !Notifs.dnd ? Theme.border : Theme.text
                        font.family: Theme.font
                        font.pixelSize: Theme.fontSize
                    }

                    MouseArea {
                        anchors.fill: parent
                        anchors.margins: -6
                        hoverEnabled: true
                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                        onEntered: notificationPanel.show(bell)
                        onExited: notificationPanel.hide(bell)
                        onClicked: mouse => {
                            if (mouse.button === Qt.LeftButton)
                                notificationPanel.click(bell);
                            else
                                Notifs.dnd = !Notifs.dnd;
                        }
                    }
                }

                Repeater {
                    model: bar.modulesAfterBell

                    BarModule {
                        panels: bar.panels
                        height: parent.height
                    }
                }
            }

            SystemPanel {
                id: systemPanel
                bar: bar
            }

            LayoutPanel {
                id: layoutPanel
                bar: bar
                home: center
            }

            BatteryPopup {
                id: batteryPopup
                bar: bar
            }

            NotificationPanel {
                id: notificationPanel
                bar: bar
            }

            Connections {
                target: Notifs

                function onPanelRequested() {
                    if (bar.screen !== Desk.screen)
                        return;
                    // under the bell when it is showing, else at the bar's right end
                    if (bell.visible && !notificationPanel.shown)
                        notificationPanel.click(bell);
                    else
                        notificationPanel.toggle();
                }
            }

            Connections {
                target: Desk

                function onBatteryRequested() {
                    if (bar.screen === Desk.screen)
                        batteryPopup.toggle();
                }
            }

            Tip {
                id: tip
                bar: bar
            }

            CalendarPopup {
                id: calendar
                bar: bar
            }

            Peek {
                id: peekPopup
                bar: bar
                switcher: switcher
            }

            Connections {
                target: shell

                function onPowerRequested() {
                    if (bar.screen !== Desk.screen)
                        return;
                    // a fullscreen window hides the bar and the panel with it: use the wofi menu there
                    if (Hyprland.focusedWorkspace?.hasFullscreen && !systemPanel.shown)
                        Quickshell.execDetached(["sh", "-c", "~/.config/hypr/scripts/power-menu.sh"]);
                    else
                        systemPanel.toggle();
                }

                function onPeekRequested(ws) {
                    if (ws > 0)
                        peekPopup.pin(ws);
                    else
                        peekPopup.close();
                }

                // from the keyboard: only on the screen that has the focus
                function onPeekStepped(by) {
                    if (Hyprland.focusedMonitor === Hyprland.monitorFor(bar.screen))
                        peekPopup.step(by);
                }

                function onPeekCommitted() {
                    peekPopup.commit();
                }
            }
        }
    }
}
