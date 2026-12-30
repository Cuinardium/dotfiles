pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Widgets

import qs.components
import qs.services
import qs.style

// One app, playing or idle (Audio.idlePrograms): icon, name, volume slider, mute.
RowLayout {
    id: root

    required property var node

    readonly property bool muted: root.node?.audio?.muted ?? false
    readonly property string iconPath: Quickshell.iconPath(Audio.programIcon(root.node), true)

    spacing: Tokens.appearance.spacing.smaller

    Item {
        Layout.preferredWidth: Tokens.size.controlSmall
        Layout.preferredHeight: Tokens.size.controlSmall

        IconImage {
            anchors.centerIn: parent
            implicitSize: Tokens.size.glyph
            visible: root.iconPath.length > 0
            source: root.iconPath
            mipmap: true
        }

        MaterialIcon {
            anchors.centerIn: parent
            visible: root.iconPath.length === 0
            text: "music_note"
            color: Theme.on_surface_variant
            font.pointSize: Tokens.appearance.fontSize.normal
        }
    }

    StyledText {
        Layout.preferredWidth: Math.round(6 * font.pointSize)
        text: Audio.programName(root.node)
        font.pointSize: Tokens.appearance.fontSize.small
        elide: Text.ElideRight
    }

    StyledSlider {
        Layout.fillWidth: true
        value: root.node?.audio?.volume ?? 0
        uiName: qsTr("%1 volume").arg(Audio.programName(root.node))
        accent: root.muted ? Theme.outline : Theme.primary
        onMoved: value => Audio.setProgramVolume(root.node, value)
    }

    IconButton {
        icon: root.muted ? "volume_off" : "volume_up"
        iconColor: root.muted ? Theme.error : Theme.primary
        fill: root.muted ? 0 : 1
        label: root.muted ? qsTr("Unmute %1").arg(Audio.programName(root.node)) : qsTr("Mute %1").arg(Audio.programName(root.node))
        onClicked: Audio.toggleProgramMute(root.node)
    }
}
