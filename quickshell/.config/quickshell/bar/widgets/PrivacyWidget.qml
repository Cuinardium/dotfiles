pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts

import qs.components
import qs.services
import qs.style
import qs.style.motions

// Mic / camera / screen-share in-use indicator. Collapses to nothing when idle.
StyledRect {
    id: root

    readonly property bool shown: Privacy.anyActive
    readonly property color activeColor: Theme.tertiary

    Layout.alignment: Qt.AlignVCenter
    implicitWidth: shown ? layout.implicitWidth + Tokens.appearance.padding.small * 2 : 0
    implicitHeight: layout.implicitHeight + Tokens.appearance.padding.small
    visible: implicitWidth > 0
    opacity: shown ? 1 : 0
    clip: true
    color: Qt.alpha(root.activeColor, 0.12)

    Behavior on implicitWidth {
        Anim { type: Anim.DefaultSpatial }
    }
    Behavior on opacity {
        Anim { type: Anim.StandardSmall }
    }

    Accessible.role: Accessible.Indicator
    Accessible.name: qsTr("Privacy indicators")

    component Indicator: MaterialIcon {
        required property bool active

        Layout.alignment: Qt.AlignVCenter
        visible: active
        color: root.activeColor
        fill: 1
        scale: active ? 1 : 0.5

        Behavior on scale {
            Anim { type: Anim.FastSpatial }
        }
    }

    RowLayout {
        id: layout

        anchors.left: parent.left
        anchors.leftMargin: Tokens.appearance.padding.small
        anchors.verticalCenter: parent.verticalCenter
        spacing: Tokens.appearance.spacing.smaller

        Indicator {
            text: "mic"
            active: Privacy.micActive
        }
        Indicator {
            text: "videocam"
            active: Privacy.cameraActive
        }
        Indicator {
            text: "screen_share"
            active: Privacy.screenActive
        }
    }
}
