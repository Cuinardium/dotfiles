pragma ComponentBehavior: Bound

import QtQuick
import Quickshell.Widgets

import qs.style
import qs.style.motions

Item {
    id: root

    required property string label
    // Material symbol name.
    property string icon: ""
    // Image url (dbusmenu entries ship their icons this way); wins over `icon`.
    property string image: ""
    property bool available: true
    property bool destructive: false
    // "" | "check" | "radio"; `checked` is only meaningful when set.
    property string checkType: ""
    property bool checked: false
    property bool hasSubmenu: false
    // Highlighted while its submenu is open, so the path stays visible.
    property bool highlighted: false
    // Every row reserves the leading slot when any row in the menu has one, so
    // labels stay aligned.
    property bool reserveLeading: false

    readonly property bool hovered: layer.hovered
    readonly property color foreground: !root.available ? Theme.outline : root.destructive ? Theme.error : Theme.on_surface
    readonly property bool hasLeading: root.checkType !== "" || root.image.length > 0 || root.icon.length > 0

    signal activated()

    implicitHeight: Tokens.size.menuRow
    implicitWidth: row.implicitWidth + Tokens.appearance.padding.normal * 2

    Accessible.role: Accessible.MenuItem
    Accessible.name: root.label
    Accessible.checkable: root.checkType !== ""
    Accessible.checked: root.checked

    Rectangle {
        anchors.fill: parent
        radius: Surfaces.inner(Surfaces.menu.radius, Tokens.appearance.padding.small)
        color: Surfaces.tonal
        opacity: root.highlighted ? 1 : 0

        Behavior on opacity {
            Anim { type: Anim.Hover }
        }
    }

    Row {
        id: row

        anchors.left: parent.left
        anchors.leftMargin: Tokens.appearance.padding.normal
        anchors.verticalCenter: parent.verticalCenter
        spacing: Tokens.appearance.spacing.smaller

        Item {
            anchors.verticalCenter: parent.verticalCenter
            visible: root.hasLeading || root.reserveLeading
            width: Tokens.size.glyph
            height: Tokens.size.glyph

            MaterialIcon {
                anchors.centerIn: parent
                visible: root.checkType !== "" || (root.image.length === 0 && root.icon.length > 0)
                text: {
                    if (root.checkType === "check")
                        return root.checked ? "check_box" : "check_box_outline_blank";
                    if (root.checkType === "radio")
                        return root.checked ? "radio_button_checked" : "radio_button_unchecked";
                    return root.icon;
                }
                fill: root.checkType !== "" && root.checked ? 1 : 0
                color: root.checkType !== "" && root.checked ? Theme.primary : root.foreground
                font.pointSize: Tokens.appearance.fontSize.normal
            }

            IconImage {
                anchors.centerIn: parent
                visible: root.checkType === "" && root.image.length > 0
                implicitSize: Tokens.size.glyph
                source: root.image
                mipmap: true
            }
        }

        StyledText {
            anchors.verticalCenter: parent.verticalCenter
            text: root.label
            color: root.foreground
            font.pointSize: Tokens.appearance.fontSize.normal
        }
    }

    MaterialIcon {
        anchors.right: parent.right
        anchors.rightMargin: Tokens.appearance.padding.small
        anchors.verticalCenter: parent.verticalCenter
        visible: root.hasSubmenu
        text: "chevron_right"
        color: root.foreground
        font.pointSize: Tokens.appearance.fontSize.normal
    }

    StateLayer {
        id: layer

        anchors.fill: parent
        radius: Surfaces.inner(Surfaces.menu.radius, Tokens.appearance.padding.small)
        effectColor: root.destructive ? Theme.error : Theme.primary
        enabled: root.available
        onClicked: root.activated()
    }
}
