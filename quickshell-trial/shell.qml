import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland

// Trial Quickshell bar that mirrors the waybar setup. Start and stop it with
// ./trial on|off; nothing else on the system points at this directory.
ShellRoot {
    id: shell

    signal peekRequested(int ws)   // 0 closes it

    // quickshell ipc -p <this dir> call peek open 4
    IpcHandler {
        target: "peek"

        function open(ws: int): void {
            shell.peekRequested(ws);
        }

        function close(): void {
            shell.peekRequested(0);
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

    Launcher {}

    ThemePicker {}

    Clipboard {}

    Emoji {}
    Screenshot {}

    Lock {}

    Variants {
        model: Quickshell.screens

        PanelWindow {
            id: bar

            required property var modelData
            readonly property string title: {
                const top = ToplevelManager.activeToplevel;
                let t = top?.activated ? (top.title ?? "") : "";
                const rewrite = (Waybar.cfg["hyprland/window"] ?? {}).rewrite ?? {};
                for (const pattern in rewrite) {
                    const re = new RegExp("^" + pattern + "$");
                    if (re.test(t))
                        return t.replace(re, rewrite[pattern]);
                }
                return t;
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
            readonly property int strip: Style.floatingBar ? 34 : 36    // the height of the bar itself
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

            Island {
                visible: Style.floatingBar && bar.title !== ""
                anchors.horizontalCenter: parent.horizontalCenter
                y: bar.inset
                width: center.textWidth + 44
                height: bar.strip
            }

            Center {
                id: center
                anchors.horizontalCenter: parent.horizontalCenter
                y: bar.inset
                width: parent.width * 0.45
                height: bar.strip
                title: bar.title
                popup: layoutPanel
            }

            Island {
                anchors.right: parent.right
                anchors.rightMargin: bar.inset
                y: bar.inset
                width: modules.width + 30
                height: bar.strip
            }

            // The bell takes the place of waybar's notification module, which
            // asks swaync: here the bar itself keeps the notifications.
            readonly property int bellAt: Waybar.rightModules.indexOf("custom/notification")
            // The bell stands in for waybar's notification module, whose script
            // must never run here: it wakes swaync, which cannot start beside
            // Quickshell. (Left out by name too: sliced by bellAt alone, the
            // lists held it for a moment while the config was loading.)
            readonly property var modulesBeforeBell: bellAt < 0 ? [] : Waybar.rightModules.slice(0, bellAt)
            readonly property var modulesAfterBell: Waybar.rightModules.slice(bellAt + 1).filter(n => n !== "custom/notification")

            readonly property var panels: ({ "custom/clock": calendar, "custom/hostname": systemPanel, "custom/battery": batteryPopup, "tip": tip })

            Row {
                id: modules
                anchors.right: parent.right
                anchors.rightMargin: Style.floatingBar ? bar.inset + 15 : 13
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
            }
        }
    }
}
