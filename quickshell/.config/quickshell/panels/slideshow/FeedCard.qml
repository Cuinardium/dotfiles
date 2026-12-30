pragma ComponentBehavior: Bound
import QtQuick
import Quickshell.Widgets

import qs.components
import qs.style
import qs.style.motions
import qs.services

// One feed: its cover (the last image seen from it), name and open windows.
Item {
    id: root

    required property string feed
    property bool selected: false

    readonly property string cover: SlideshowCovers.urlFor(root.feed)
    readonly property bool isPrivate: SlideshowCovers.isPrivate(root.feed)
    readonly property bool coverHidden: SlideshowCovers.isHidden(root.feed)
    readonly property int openCount: Slideshow.openCount(root.feed)
    readonly property bool starting: Slideshow.starting.some(p => p.feed === root.feed)

    signal clicked

    HoverHandler {
        id: hover
    }

    ClippingRectangle {
        anchors.fill: parent
        radius: Tokens.appearance.rounding.small
        color: "transparent"

        // Without a cover the card still has to look like one.
        Rectangle {
            anchors.fill: parent
            gradient: Gradient {
                GradientStop { position: 0; color: Qt.alpha(Theme.primary, 0.26) }
                GradientStop { position: 1; color: Qt.alpha(Theme.tertiary, 0.1) }
            }

            MaterialIcon {
                anchors.centerIn: parent
                anchors.verticalCenterOffset: -10
                text: root.isPrivate ? "lock" : root.coverHidden ? "visibility_off" : "photo_library"
                color: Qt.alpha(Theme.primary, 0.7)
                font.pointSize: Tokens.appearance.fontSize.extraLarge
            }
        }

        Image {
            id: image
            anchors.fill: parent
            source: root.cover
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            opacity: image.status === Image.Ready ? 1 : 0
            scale: root.selected ? 1.06 : 1

            Behavior on opacity {
                Anim { type: Anim.Standard }
            }
            Behavior on scale {
                Anim { type: Anim.FastSpatial }
            }
        }

        // Keeps the name readable over any image.
        Rectangle {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            height: parent.height * 0.5
            gradient: Gradient {
                GradientStop { position: 0; color: "transparent" }
                GradientStop { position: 1; color: Qt.alpha(Theme.surface_container_lowest, 0.88) }
            }
        }

        StyledText {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.margins: Tokens.appearance.padding.normal
            text: root.feed
            color: root.selected ? Theme.primary : Theme.on_surface
            font.pointSize: Tokens.appearance.fontSize.small
            font.weight: Font.DemiBold
            elide: Text.ElideRight
        }

        StateLayer {
            radius: Tokens.appearance.rounding.small
            effectColor: Theme.on_surface
            acceptsWheel: false
            uiName: root.feed
            onClicked: root.clicked()
        }

        // Windows already open on it. Opening another is allowed; this makes
        // it a choice, not a surprise.
        Rectangle {
            anchors.top: parent.top
            anchors.right: parent.right
            anchors.margins: Tokens.appearance.padding.small
            visible: root.openCount > 0 || root.starting
            width: Math.max(height, badge.implicitWidth + 2 * Tokens.appearance.padding.small)
            height: 22
            radius: Tokens.appearance.rounding.full
            color: Theme.primary

            Row {
                id: badge
                anchors.centerIn: parent
                spacing: 2

                MaterialIcon {
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.openCount > 0 ? "play_arrow" : "hourglass_top"
                    fill: 1
                    color: Theme.on_primary
                    font.pointSize: Tokens.appearance.fontSize.small
                }
                StyledText {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: root.openCount > 1
                    text: root.openCount
                    color: Theme.on_primary
                    font.pointSize: Tokens.appearance.fontSize.smaller
                    font.weight: Font.DemiBold
                }
            }
        }

        Rectangle {
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.margins: Tokens.appearance.padding.smaller
            visible: !root.isPrivate && hover.hovered
            width: 26
            height: 26
            radius: Tokens.appearance.rounding.full
            color: Qt.alpha(Theme.surface_container_lowest, 0.7)

            IconButton {
                anchors.fill: parent
                icon: root.coverHidden ? "visibility" : "visibility_off"
                iconColor: Theme.on_surface
                iconSize: Tokens.appearance.fontSize.small
                label: root.coverHidden ? qsTr("Show cover (v)") : qsTr("Hide cover (v)")
                onClicked: SlideshowCovers.toggleHidden(root.feed)
            }
        }
    }
}
