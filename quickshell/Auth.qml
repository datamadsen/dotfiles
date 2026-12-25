import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Polkit
import Quickshell.Wayland

// The password prompt for things that need administrator rights (pkexec, the
// app store, systemctl ...): this shell is the session's polkit agent. The
// keyring's questions (unlock the login keyring ...) are put here too:
// keyring.py takes them in place of the GTK dialog of gcr-prompter.
//   enter    answer
//   escape   cancel the request
// Only one agent can be registered in a session, so no other may be running.
PanelWindow {
    id: root

    property var demo: null        // stands in for a request, to look at the panel (IPC "auth preview")
    property var keyring: null     // a question from the keyring, in the shape of a polkit request
    readonly property var flow: demo ?? keyring ?? agent.flow
    readonly property bool open: demo !== null || keyring !== null || agent.isActive
    readonly property bool confirmOnly: flow?.confirmOnly ?? false   // a yes or no, no password
    property string problem: ""    // why the last answer was not taken
    // what was asked, kept while the panel fades out after the request has gone
    property string message: ""
    property string action: ""
    property string who: ""

    readonly property bool waiting: open && !(flow?.isResponseRequired ?? false)   // polkit is checking the answer
    readonly property string prompt: (flow?.inputPrompt ?? "").replace(/:\s*$/, "") || "Password"
    readonly property string note: problem || (flow?.supplementaryMessage ?? "")
    readonly property bool noteIsError: problem !== "" || (flow?.supplementaryIsError ?? false)

    function submit() {
        if (!flow || waiting || (input.text === "" && !confirmOnly))
            return;
        problem = "";
        const answer = input.text;
        input.text = "";
        flow.submit(answer);
    }

    function cancel() {
        if (demo)
            demo = null;
        else if (flow)
            flow.cancelAuthenticationRequest();
    }

    // one line from keyring.py: a question, or word that the question has gone
    function heard(line) {
        let said;
        try {
            said = JSON.parse(line);
        } catch (e) {
            return;
        }
        if (said.close) {
            keyring = null;
            return;
        }
        if (!said.ask)
            return;
        const tell = what => prompter.write(JSON.stringify(what) + "\n");
        const question = {
            message: said.message || said.title,
            actionId: said.description,
            wordy: true,
            confirmOnly: said.ask === "confirm",
            inputPrompt: "Password",
            isResponseRequired: true,
            supplementaryMessage: "",
            supplementaryIsError: false,
            selectedIdentity: null,
            submit: answer => {
                tell(question.confirmOnly ? { ok: true } : { answer: answer });
                root.keyring = Object.assign({}, question, { isResponseRequired: false });
            },
            cancelAuthenticationRequest: () => {
                tell({ cancel: true });
                root.keyring = null;
            }
        };
        keyring = question;
        // the keyring asks again after a wrong answer, and says why
        if (said.warning)
            fail(said.warning);
    }

    function fail(why) {
        problem = why;
        input.text = "";
        shake.restart();
    }

    onOpenChanged: {
        input.text = "";
        problem = "";
        if (open)
            input.forceActiveFocus();
    }
    onFlowChanged: {
        if (!flow)
            return;
        message = flow.message ?? "";
        action = flow.actionId ?? "";
        who = flow.selectedIdentity?.displayName ?? "";
    }

    screen: Desk.screen
    visible: open || backdrop.opacity > 0
    color: "transparent"
    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "quickshell:auth"
    WlrLayershell.keyboardFocus: open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    PolkitAgent {
        id: agent
    }

    Connections {
        target: agent.flow
        ignoreUnknownSignals: true

        // polkit asks again after a wrong answer
        function onAuthenticationFailed() {
            root.fail("Wrong password");
        }
    }

    Process {
        id: prompter

        command: [Quickshell.shellPath("keyring.py")]
        running: true
        stdinEnabled: true
        stdout: SplitParser {
            onRead: line => root.heard(line)
        }
        onExited: {
            root.keyring = null;
            again.restart();
        }
    }

    // keyring.py leaves when another prompter takes its place on the bus
    Timer {
        id: again
        interval: 5000
        onTriggered: prompter.running = true
    }

    IpcHandler {
        target: "auth"

        // the panel with a made-up request, which goes nowhere
        function preview(): void {
            root.demo = {
                message: "Authentication is required to install software",
                actionId: "org.example.preview",
                inputPrompt: "Password: ",
                isResponseRequired: true,
                supplementaryMessage: "",
                supplementaryIsError: false,
                selectedIdentity: { displayName: Quickshell.env("USER") },
                submit: () => root.fail("Wrong password")
            };
        }

        function close(): void {
            root.cancel();
        }

        function registered(): bool {
            return agent.isRegistered;
        }
    }

    Rectangle {
        id: backdrop

        anchors.fill: parent
        color: Qt.darker(Theme.base, 1.6)
        opacity: root.open ? 0.55 : 0
        Behavior on opacity { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }

        MouseArea {
            anchors.fill: parent   // a click beside the panel does not cancel: too easy to do by accident
        }
    }

    Box {
        id: box

        anchors.centerIn: parent
        anchors.horizontalCenterOffset: 0
        width: 460
        height: column.height + 52
        radius: Style.radiusLarge
        color: Style.surface
        border.color: Style.outline
        border.width: 1
        opacity: root.open ? 1 : 0
        scale: root.open ? 1 : 0.97
        Behavior on opacity { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
        Behavior on scale { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }

        Shadow {
            depth: 3
        }

        SequentialAnimation {
            id: shake
            NumberAnimation { target: box; property: "anchors.horizontalCenterOffset"; to: -14; duration: 50 }
            NumberAnimation { target: box; property: "anchors.horizontalCenterOffset"; to: 12; duration: 70 }
            NumberAnimation { target: box; property: "anchors.horizontalCenterOffset"; to: -8; duration: 70 }
            NumberAnimation { target: box; property: "anchors.horizontalCenterOffset"; to: 0; duration: 60 }
        }

        Column {
            id: column

            x: 28
            y: 26
            width: parent.width - 56
            spacing: 10

            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: String.fromCodePoint(0xF033E)   // a padlock
                color: Theme.border
                font.family: Theme.font
                font.pixelSize: 34
            }

            Text {
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.Wrap
                textFormat: Text.PlainText
                text: root.message
                color: Theme.text
                font.family: Theme.font
                font.pixelSize: 17
            }

            // which action it is, and whose password is asked for
            Text {
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                elide: wrapMode === Text.NoWrap ? Text.ElideMiddle : Text.ElideNone
                wrapMode: (root.flow?.wordy ?? false) ? Text.Wrap : Text.NoWrap
                textFormat: Text.PlainText
                text: root.action + (root.who ? "  \u00b7  as " + root.who : "")
                color: Theme.dim
                font.family: Theme.font
                font.pixelSize: 13
            }

            Item {
                width: 1
                height: 4
            }

            Box {
                width: parent.width
                height: 46
                radius: Style.radiusSmall
                color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, Theme.dark ? 0.07 : 0.09)
                border.width: 1
                border.color: root.noteIsError ? Theme.border : "transparent"
                opacity: root.waiting ? 0.5 : 1
                Behavior on opacity { NumberAnimation { duration: 150 } }

                TextInput {
                    id: input

                    anchors.fill: parent
                    anchors.leftMargin: 14
                    anchors.rightMargin: 14
                    verticalAlignment: TextInput.AlignVCenter
                    focus: true
                    clip: true
                    echoMode: (root.flow?.responseVisible ?? false) ? TextInput.Normal : TextInput.Password
                    passwordCharacter: "\u25cf"
                    readOnly: root.waiting || root.confirmOnly
                    color: Theme.text
                    selectionColor: Theme.border
                    font.family: Theme.font
                    font.pixelSize: 17
                    onTextEdited: root.problem = ""
                    Keys.onReturnPressed: root.submit()
                    Keys.onEnterPressed: root.submit()
                    Keys.onEscapePressed: root.cancel()

                    Text {
                        visible: input.text === ""
                        anchors.verticalCenter: parent.verticalCenter
                        text: root.waiting ? "Checking\u2026" : root.confirmOnly ? "Enter to continue" : root.prompt
                        color: Theme.dim
                        opacity: 0.7
                        font: input.font
                    }
                }
            }

            Text {
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.Wrap
                textFormat: Text.PlainText
                text: root.note || "Enter to confirm  \u00b7  Esc to cancel"
                color: root.noteIsError ? Theme.text : Theme.dim
                font.family: Theme.font
                font.pixelSize: 13
            }
        }
    }
}
