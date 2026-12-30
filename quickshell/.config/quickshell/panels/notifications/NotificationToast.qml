pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Services.Notifications
import qs
import qs.components
import qs.services
import qs.style
import qs.style.motions

// Stack of up to Toasts.maxVisible cards in the top-right corner, newest on
// top. The window is a fixed column; the mask keeps clicks outside the cards
// going to whatever is underneath.
PanelWindow {
    id: toast

    anchors.top: true
    anchors.right: true

    readonly property bool shouldShow: Toasts.toasts.length > 0 && !ShellState.isOpen("notifications")

    property int cardWidth: Tokens.size.sidePanel
    property int cardMargin: Tokens.size.bar + Tokens.appearance.spacing.smaller
    property int rightMargin: Tokens.appearance.spacing.larger

    implicitWidth: cardWidth
    implicitHeight: Math.round(screen.height * 0.8)

    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    // Stay up until the last card has slid out.
    visible: shouldShow || list.count > 0 || list.removing
    // Keyboard only while a reply field is open (the grab below delivers it).
    focusable: Toasts.replying

    UiWindow {
        name: "toasts"
        active: toast.shouldShow
        info: ({ paused: Toasts.paused, replying: Toasts.replying })
    }

    mask: Region {
        item: hitArea
    }

    HyprlandFocusGrab {
        active: Toasts.replying && toast.visible
        windows: [toast]
        onCleared: Toasts.closeReplies()
    }

    Item {
        id: hitArea
        x: toast.cardMargin
        y: toast.cardMargin
        width: toast.cardWidth - toast.cardMargin - toast.rightMargin
        height: Math.min(list.contentHeight, toast.height - toast.cardMargin)
    }

    ListView {
        id: list

        property bool removing: false

        x: toast.cardMargin
        y: toast.cardMargin
        width: toast.cardWidth - toast.cardMargin - toast.rightMargin
        height: toast.height - toast.cardMargin
        interactive: false
        spacing: Tokens.appearance.spacing.smaller

        // Over any card pauses every timer; the mask limits it to the cards.
        HoverHandler {
            onHoveredChanged: Toasts.hovered = hovered
        }

        model: ScriptModel {
            values: toast.shouldShow ? Toasts.toasts : []
        }

        add: Transition {
            ParallelAnimation {
                Anim { property: "x"; from: list.width + toast.rightMargin; to: 0; type: Anim.Panel }
                Anim { property: "opacity"; from: 0; to: 1; type: Anim.Fade }
            }
        }
        remove: Transition {
            SequentialAnimation {
                PropertyAction { target: list; property: "removing"; value: true }
                ParallelAnimation {
                    Anim { property: "x"; to: list.width + toast.rightMargin; type: Anim.Panel }
                    Anim { property: "opacity"; to: 0; type: Anim.Fade }
                }
                PropertyAction { target: list; property: "removing"; value: false }
            }
        }
        // Also finishes an add transition a quick burst interrupted, which
        // would otherwise leave that card half faded or off to the side.
        displaced: Transition {
            ParallelAnimation {
                Anim { property: "y"; type: Anim.Reflow }
                Anim { property: "x"; to: 0; type: Anim.Reflow }
                Anim { property: "opacity"; to: 1; type: Anim.Fade }
            }
        }

        delegate: NotificationCard {
            id: card
            required property Notification modelData
            width: list.width
            notification: modelData
            compact: true

            onActivated: {
                Toasts.remove(card.modelData);
                Notifications.activate(card.modelData);
            }
            onReplyOpenChanged: Toasts.setReplyOpen(card, card.replyOpen)
            Component.onDestruction: Toasts.setReplyOpen(card, false)

            Connections {
                target: Toasts
                function onCloseReplies(): void {
                    card.closeReply();
                }
            }
        }
    }
}
