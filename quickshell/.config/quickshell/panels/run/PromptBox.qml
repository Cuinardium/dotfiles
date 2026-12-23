pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts

import qs.components
import qs.services.launcher
import qs.style

// Second step of a new agent: the chosen project, and room for the first
// message. ↵ launches, shift+↵ is a new line, ⌫ on nothing goes back.
Rectangle {
    id: root

    property alias text: input.text
    readonly property var project: AgentsLaunch.pendingEntry

    // The mode tabs' keys, handled by the panel.
    signal modeKey(int step)

    function focusInput(): void {
        input.forceActiveFocus();
    }

    implicitHeight: 232
    radius: Tokens.appearance.rounding.large
    color: Qt.alpha(Theme.primary, 0.1)

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: Tokens.appearance.padding.large
        spacing: Tokens.appearance.spacing.small

        RowLayout {
            Layout.fillWidth: true
            spacing: Tokens.appearance.spacing.smaller

            IconButton {
                size: 36
                icon: "arrow_back"
                label: qsTr("Back to projects")
                onClicked: Launcher.leaveMode()
            }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 0

                StyledText {
                    Layout.fillWidth: true
                    text: root.project?.title ?? ""
                    color: Theme.primary
                    font.pointSize: Tokens.appearance.fontSize.normal
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                }
                StyledText {
                    Layout.fillWidth: true
                    text: AgentsLaunch.shortPath(root.project?.dir ?? "")
                    color: Theme.on_surface_variant
                    font.pointSize: Tokens.appearance.fontSize.smaller
                    elide: Text.ElideMiddle
                }
            }
            BranchChip {
                branch: AgentsLaunch.branches[root.project?.dir ?? ""] ?? ""
                maxTextWidth: 240
            }
        }

        Flickable {
            id: scroller
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.leftMargin: Tokens.appearance.padding.small
            Layout.rightMargin: Tokens.appearance.padding.small
            contentHeight: input.implicitHeight
            boundsBehavior: Flickable.StopAtBounds
            clip: true

            TextEdit {
                id: input
                width: scroller.width
                height: Math.max(implicitHeight, scroller.height)
                wrapMode: TextEdit.Wrap
                textFormat: TextEdit.PlainText
                color: Theme.on_surface
                selectionColor: Qt.alpha(Theme.primary, 0.4)
                font.pixelSize: Tokens.appearance.fontSize.large
                font.family: Tokens.appearance.fontFamily.sans

                StyledText {
                    visible: input.text === ""
                    text: qsTr("First message (optional)")
                    color: Theme.on_surface_variant
                    font.pixelSize: input.font.pixelSize
                }

                onTextChanged: if (AgentsLaunch.step === "prompt") Launcher.input(input.text)
                onCursorRectangleChanged: {
                    const c = input.cursorRectangle;
                    if (c.y < scroller.contentY)
                        scroller.contentY = c.y;
                    else if (c.y + c.height > scroller.contentY + scroller.height)
                        scroller.contentY = c.y + c.height - scroller.height;
                }

                Keys.onPressed: event => {
                    const ctrl = event.modifiers & Qt.ControlModifier;
                    const k = event.key;
                    if ((k === Qt.Key_Return || k === Qt.Key_Enter) && !(event.modifiers & Qt.ShiftModifier))
                        Launcher.activate(0);
                    else if (k === Qt.Key_Backspace && input.text === "")
                        Launcher.leaveMode();
                    // With text, ctrl+arrows keep moving by words.
                    else if (ctrl && input.text === "" && (k === Qt.Key_Left || k === Qt.Key_Right))
                        AgentsLaunch.cycle(k === Qt.Key_Left ? -1 : 1);
                    else if (ctrl && (k === Qt.Key_Tab || k === Qt.Key_Backtab))
                        root.modeKey(k === Qt.Key_Tab ? 1 : -1);
                    else
                        return;
                    event.accepted = true;
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true

            KindPicker {
                onPicked: root.focusInput()
            }
            Item {
                Layout.fillWidth: true
            }
            ActionButton {
                implicitHeight: 36
                icon: "rocket_launch"
                text: qsTr("Launch")
                onClicked: Launcher.activate(0)
            }
        }
    }
}
