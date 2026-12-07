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

            // the power icon goes right after the clock
            readonly property int clockAt: Waybar.rightModules.indexOf("custom/clock")
            readonly property var modulesBeforePower: clockAt < 0 ? Waybar.rightModules : Waybar.rightModules.slice(0, clockAt + 1)
            readonly property var modulesAfterPower: clockAt < 0 ? [] : Waybar.rightModules.slice(clockAt + 1)

            screen: modelData
            anchors {
                top: true
                left: true
                right: true
            }
            implicitHeight: 36
            color: Theme.base

            Workspaces {
                id: switcher
                anchors.left: parent.left
                anchors.leftMargin: 7
                height: parent.height
                screen: bar.screen
                peek: peekPopup
            }

            Center {
                anchors.centerIn: parent
                width: parent.width * 0.45
                height: parent.height
                title: bar.title
            }

            Row {
                anchors.right: parent.right
                anchors.rightMargin: 13
                height: parent.height
                spacing: 13

                Repeater {
                    model: bar.modulesBeforePower

                    ScriptModule {
                        required property string modelData
                        conf: Waybar.cfg[modelData]
                        popup: modelData === "custom/clock" ? calendar : tip
                        height: parent.height
                    }
                }

                // power menu, right after the clock
                Item {
                    width: powerIcon.implicitWidth
                    height: parent.height

                    Text {
                        id: powerIcon
                        anchors.centerIn: parent
                        text: String.fromCodePoint(0xF0425)
                        color: powerPanel.shown || powerArea.containsMouse ? Theme.border : Theme.text
                        font.family: Theme.font
                        font.pixelSize: Theme.fontSize
                        Behavior on color { ColorAnimation { duration: 150 } }
                    }

                    MouseArea {
                        id: powerArea
                        anchors.fill: parent
                        anchors.margins: -6
                        hoverEnabled: true
                        onClicked: powerPanel.toggle()
                    }
                }

                Repeater {
                    model: bar.modulesAfterPower

                    ScriptModule {
                        required property string modelData
                        conf: Waybar.cfg[modelData]
                        popup: modelData === "custom/clock" ? calendar : tip
                        height: parent.height
                    }
                }
            }

            PowerPanel {
                id: powerPanel
                bar: bar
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
                    if (Hyprland.focusedWorkspace?.hasFullscreen && !powerPanel.shown)
                        Quickshell.execDetached(["sh", "-c", "~/.config/hypr/scripts/power-menu.sh"]);
                    else
                        powerPanel.toggle();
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
