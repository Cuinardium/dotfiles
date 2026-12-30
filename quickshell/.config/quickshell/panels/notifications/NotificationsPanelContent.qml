pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Quickshell
import qs
import qs.style
import qs.style.motions
import qs.services
import qs.components

// History: groups of notifications, newest at the top (BottomToTop).
// Keyboard (forwarded by the panel through handleKey): ↑/↓ move the
// highlight, Delete dismisses, Enter activates, Space expands a stack.
Item {
    id: root

    // Set by the first arrow press after opening, so mouse users never see
    // the keyboard highlight.
    property bool keyboardActive: false
    // Key of the highlighted group, "" for none.
    readonly property string currentGroup: root.keyboardActive ? notifList.currentItem?.modelData ?? "" : ""

    // On open: no highlight, and scrolled to the newest (BottomToTop starts at
    // index 0, the oldest, when the list overflows).
    function reset(): void {
        root.keyboardActive = false;
        notifList.currentIndex = -1;
        Qt.callLater(() => notifList.positionViewAtEnd());
    }

    function handleKey(event: var): void {
        const count = notifList.count;
        if (count === 0)
            return;
        // BottomToTop: visually up is a higher index.
        const step = event.key === Qt.Key_Up ? 1 : event.key === Qt.Key_Down ? -1 : 0;
        if (step !== 0) {
            if (!root.keyboardActive || notifList.currentIndex < 0) {
                root.keyboardActive = true;
                notifList.currentIndex = count - 1;
            } else {
                notifList.currentIndex = Math.max(0, Math.min(count - 1, notifList.currentIndex + step));
            }
            notifList.positionViewAtIndex(notifList.currentIndex, ListView.Contain);
            event.accepted = true;
            return;
        }

        const group = root.keyboardActive ? notifList.currentItem : null;
        if (!group)
            return;
        if (event.key === Qt.Key_Delete) {
            group.dismissNewest();
            event.accepted = true;
        } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
            group.activate();
            event.accepted = true;
        } else if (event.key === Qt.Key_Space && group.stacked) {
            group.toggle();
            event.accepted = true;
        }
    }

    // Visible cards swipe out one by one, then everything else (off-screen
    // delegates, collapsed stacks) goes at once.
    function clearAll(): void {
        let delay = 0;
        for (let i = notifList.count - 1; i >= 0; i--) {
            const group = notifList.itemAtIndex(i);
            if (group)
                delay = group.dismissVisible(delay, 80);
        }
        clearRest.interval = delay + 450;
        clearRest.restart();
    }

    Timer {
        id: clearRest
        onTriggered: Notifications.clearAll()
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: Tokens.appearance.spacing.small

        RowLayout {
            Layout.fillWidth: true
            Layout.topMargin: Tokens.appearance.spacing.small
            Layout.bottomMargin: Tokens.appearance.spacing.small
            visible: notifList.count > 0

            StyledText {
                Layout.fillWidth: true
                text: "Notifications"
                font.pointSize: Tokens.appearance.fontSize.larger
                color: Theme.primary
            }

            Item {
                implicitWidth: 28
                implicitHeight: 28

                MaterialIcon {
                    anchors.centerIn: parent
                    text: "delete_sweep"
                    color: Theme.error
                }

                StateLayer {
                    radius: Tokens.appearance.rounding.full
                    uiName: "Clear all"
                    onClicked: root.clearAll()
                }
            }
        }

        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true

            ListView {
                id: notifList
                anchors.top: parent.top
                anchors.left: parent.left
                anchors.right: parent.right
                height: Math.min(contentHeight, parent.height)
                model: ScriptModel {
                    values: Notifications.groups.map(g => g.key)
                }
                verticalLayoutDirection: ListView.BottomToTop
                spacing: Tokens.appearance.spacing.smaller
                currentIndex: -1
                // Instantiate everything: with variable-height delegates the
                // content height is otherwise an estimate that changes as the
                // view's own height (bound to it) changes. It's a short list.
                cacheBuffer: 10000
                keyNavigationEnabled: false

                // Slides between groups instead of snapping (see
                // WorkspaceSlidingBackground). Drawn over the cards as an
                // outline since they have their own fill.
                highlightFollowsCurrentItem: false
                highlight: Rectangle {
                    z: 2
                    x: 0
                    width: notifList.width
                    y: notifList.currentItem?.y ?? 0
                    height: notifList.currentItem?.height ?? 0
                    visible: root.keyboardActive && notifList.currentItem !== null
                    radius: Tokens.appearance.rounding.normal
                    color: "transparent"
                    border.width: 2
                    border.color: Theme.primary

                    Behavior on y {
                        Anim { type: Anim.DefaultSpatial }
                    }
                    Behavior on height {
                        Anim { type: Anim.DefaultSpatial }
                    }
                }

                remove: Transition {
                    ParallelAnimation {
                        NumberAnimation { property: "opacity"; to: 0; duration: 200; easing.type: Easing.OutCubic }
                        NumberAnimation { property: "_heightFactor"; to: 0; duration: 200; easing.type: Easing.InCubic }
                    }
                }
                displaced: Transition {
                    NumberAnimation {
                        properties: "y"
                        duration: 250
                        easing.type: Easing.OutCubic
                    }
                }

                delegate: NotificationGroup {
                    width: notifList.width
                }
            }
        }
    }

    ColumnLayout {
        anchors.centerIn: parent
        visible: notifList.count === 0
        spacing: Tokens.appearance.spacing.smaller

        MaterialIcon {
            Layout.alignment: Qt.AlignHCenter
            text: "notifications_off"
            color: Theme.on_surface_variant
            font.pointSize: Tokens.appearance.fontSize.extraLarge
        }

        StyledText {
            Layout.alignment: Qt.AlignHCenter
            text: "No notifications"
            color: Theme.on_surface_variant
        }
    }
}
