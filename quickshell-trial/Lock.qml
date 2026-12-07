import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

// The lock screen, in the trial bar's style. hypridle locks through
// hypr/scripts/lock.sh, which asks for it here and falls back to hyprlock
// when this bar is not running.
//   quickshell ipc call lock lock      lock the session
//   quickshell ipc call lock unlock    let go of the lock: used after a resume
//                                      from hibernation, and from another terminal
//                                      (Ctrl+Alt+F3) should the screen misbehave
//   quickshell ipc call lock preview   the look, without locking (Escape leaves)
Scope {
    id: root

    property bool previewing: false

    IpcHandler {
        target: "lock"

        function preview(): void {
            root.previewing = !root.previewing;
        }

        function lock(): void {
            root.previewing = false;
            session.locked = true;
        }

        function unlock(): void {
            session.locked = false;
        }
    }

    WlSessionLock {
        id: session

        WlSessionLockSurface {
            color: Theme.base

            LockView {
                anchors.fill: parent
                onUnlocked: session.locked = false
            }
        }
    }

    // the same picture as an ordinary window on top of everything
    Loader {
        active: root.previewing

        sourceComponent: PanelWindow {
            screen: Desk.screen
            anchors {
                top: true
                bottom: true
                left: true
                right: true
            }
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "quickshell:lock-preview"
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
            color: Theme.base

            LockView {
                anchors.fill: parent
                preview: true
                onUnlocked: root.previewing = false
                onDismissed: root.previewing = false
            }
        }
    }
}
