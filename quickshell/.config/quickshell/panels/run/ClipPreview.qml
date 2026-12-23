import QtQuick
import Quickshell.Widgets

import qs.components
import qs.style
import qs.style.motions

// The selected clipboard entry, big enough to recognise.
ClippingRectangle {
    id: root

    // { image, text, info } or null.
    property var entry: null
    readonly property string image: root.entry?.image ?? ""

    radius: Tokens.appearance.rounding.normal
    color: Qt.alpha(Theme.primary, 0.08)

    Image {
        id: picture
        anchors.fill: parent
        anchors.margins: Tokens.appearance.padding.normal
        anchors.bottomMargin: info.height + 2 * Tokens.appearance.padding.normal
        visible: root.image !== ""
        source: root.image !== "" ? "file://" + root.image : ""
        sourceSize.width: 700
        sourceSize.height: 900
        fillMode: Image.PreserveAspectFit
        asynchronous: true
        opacity: picture.status === Image.Ready ? 1 : 0

        Behavior on opacity {
            Anim {
                type: Anim.StandardSmall
            }
        }
    }

    StyledText {
        anchors.fill: parent
        anchors.margins: Tokens.appearance.spacing.normal
        visible: root.image === "" && root.entry !== null
        text: root.entry?.text ?? ""
        wrapMode: Text.WrapAtWordBoundaryOrAnywhere
        elide: Text.ElideRight
        lineHeight: 1.25
        color: Theme.on_surface
        font.pointSize: Tokens.appearance.fontSize.small
    }

    StyledText {
        id: info
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: Tokens.appearance.padding.normal
        visible: root.image !== ""
        text: root.entry?.info ?? ""
        color: Theme.on_surface_variant
        font.pointSize: Tokens.appearance.fontSize.smaller
    }
}
