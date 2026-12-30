pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Quickshell.Widgets

import qs.components
import qs.style
import qs.style.motions
import qs.services

// One open slideshow: what it shows and its controls. A key starting with
// "starting:" is a window launched from the picker that hasn't registered yet.
Item {
    id: root

    required property string modelData
    property bool selected: false

    readonly property bool placeholder: root.modelData.startsWith("starting:")
    readonly property var session: root.placeholder ? null : Slideshow.sessions.find(s => s.id === root.modelData) ?? null
    readonly property var pending: root.placeholder ? Slideshow.starting.find(p => `starting:${p.feed}:${p.at}` === root.modelData) ?? null : null

    readonly property string feed: root.session?.feed ?? root.pending?.feed ?? ""
    readonly property string query: root.session?.query ?? root.pending?.query ?? ""
    readonly property string path: root.session?.last_path ?? ""
    readonly property bool paused: root.session?.paused ?? false
    // Registered but no image yet: still loading, like a placeholder.
    readonly property bool loading: root.placeholder || root.path === ""

    signal action(string name)
    signal clicked

    // The controls show on the row being driven: by the keys or the mouse.
    readonly property bool active: root.selected || hover.hovered

    HoverHandler {
        id: hover
    }

    Rectangle {
        anchors.fill: parent
        radius: Tokens.appearance.rounding.normal
        color: Qt.alpha(Theme.primary, 0.06)
    }

    StateLayer {
        radius: Tokens.appearance.rounding.normal
        effectColor: Theme.primary
        acceptsWheel: false
        uiName: `Session ${root.modelData}`
        onClicked: root.clicked()
    }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: Tokens.appearance.padding.small
        anchors.rightMargin: Tokens.appearance.padding.normal
        spacing: Tokens.appearance.spacing.small

        ClippingRectangle {
            Layout.preferredWidth: 104
            Layout.preferredHeight: root.height - 2 * Tokens.appearance.padding.small
            radius: Tokens.appearance.rounding.small
            color: Qt.alpha(Theme.primary, 0.12)

            readonly property bool video: Slideshow.isVideo(root.path)

            Image {
                id: thumb
                anchors.fill: parent
                visible: !parent.video && root.path !== ""
                source: visible && Slideshow.synced ? "file://" + root.path : ""
                // The pool has 4K+ images: decode at thumbnail size.
                sourceSize.width: 320
                sourceSize.height: 320
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                opacity: thumb.status === Image.Ready ? 1 : 0

                Behavior on opacity {
                    Anim {
                        type: Anim.StandardSmall
                    }
                }
            }

            MaterialIcon {
                id: stateIcon
                anchors.centerIn: parent
                visible: root.loading || parent.video || thumb.status === Image.Error
                text: root.loading ? "hourglass_top" : parent.video ? "movie" : "image"
                color: Theme.on_surface_variant
                font.pointSize: Tokens.appearance.fontSize.larger

                // Busy pulse (as in VocalinuxWidget) while the first image is
                // on its way.
                SequentialAnimation on scale {
                    running: root.loading
                    loops: Animation.Infinite
                    onRunningChanged: if (!running) stateIcon.scale = 1
                    NumberAnimation {
                        to: 0.82
                        duration: Tokens.appearance.animDurations.expressiveSlowSpatial
                        easing.type: Easing.InOutSine
                    }
                    NumberAnimation {
                        to: 1
                        duration: Tokens.appearance.animDurations.expressiveSlowSpatial
                        easing.type: Easing.InOutSine
                    }
                }
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 1

            StyledText {
                Layout.fillWidth: true
                text: root.feed
                color: root.selected ? Theme.primary : Theme.on_surface
                font.pointSize: Tokens.appearance.fontSize.normal
                font.weight: Font.Medium
                elide: Text.ElideRight
                maximumLineCount: 1
            }

            StyledText {
                Layout.fillWidth: true
                text: {
                    const parts = [];
                    if (root.session)
                        parts.push(root.session.interval_s + "s");
                    if (root.query)
                        parts.push(`"${root.query}"`);
                    if (root.loading)
                        parts.push(qsTr("starting…"));
                    else if (root.paused)
                        parts.push(qsTr("paused"));
                    return parts.join("  ·  ");
                }
                color: root.paused ? Theme.primary : Theme.on_surface_variant
                font.pointSize: Tokens.appearance.fontSize.smaller
                elide: Text.ElideRight
                maximumLineCount: 1
            }
        }

        Row {
            visible: !root.placeholder && opacity > 0
            opacity: root.active ? 1 : 0
            spacing: 2

            Behavior on opacity {
                Anim {
                    type: Anim.StandardSmall
                }
            }

            IconButton {
                size: 32
                icon: "skip_previous"
                label: qsTr("Back")
                onClicked: root.action("back")
            }
            IconButton {
                size: 32
                icon: root.paused ? "play_arrow" : "pause"
                fill: root.paused ? 1 : 0
                label: root.paused ? qsTr("Resume") : qsTr("Pause")
                onClicked: root.action("pause")
            }
            IconButton {
                size: 32
                icon: "skip_next"
                label: qsTr("Next")
                onClicked: root.action("next")
            }
            IconButton {
                size: 32
                icon: "star"
                label: qsTr("Keep")
                onClicked: root.action("keep")
            }
            IconButton {
                size: 32
                icon: "close"
                iconColor: Theme.error
                label: qsTr("Close")
                onClicked: root.action("stop")
            }
        }
    }
}
