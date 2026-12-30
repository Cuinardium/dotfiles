pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Quickshell.Widgets

import qs.components
import qs.style
import qs.style.motions

import "../../services/launcher/FuzzyMatch.js" as Fuzzy

// One launcher result. Roles come from Launcher.model; the selection
// background is the list's sliding highlight, not drawn here.
Item {
    id: root

    required property int index
    required property string key
    required property string icon
    required property string title
    required property string titleIndices
    required property string subtitle
    required property bool actionable
    // Agent projects: the git branch, and the kinds already running there.
    required property string branch
    required property string running

    property bool selected: false

    signal clicked

    StateLayer {
        radius: Tokens.appearance.rounding.normal
        effectColor: Theme.primary
        acceptsWheel: false
        uiName: root.title
        onClicked: root.clicked()
    }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: Tokens.appearance.padding.medium
        anchors.rightMargin: Tokens.appearance.padding.large
        spacing: Tokens.appearance.spacing.small

        Item {
            Layout.preferredWidth: Tokens.size.thumbnail
            Layout.preferredHeight: Tokens.size.thumbnail

            IconImage {
                anchors.fill: parent
                anchors.margins: Tokens.appearance.spacing.extraSmall
                visible: root.icon.startsWith("image://")
                source: visible ? root.icon : ""
                mipmap: true
            }

            MaterialIcon {
                anchors.centerIn: parent
                visible: root.icon.startsWith("material:")
                text: visible ? root.icon.slice("material:".length) : ""
                color: root.selected ? Theme.primary : Theme.on_surface_variant
                font.pointSize: Tokens.appearance.fontSize.larger
            }

            // Clipboard images: a rounded thumbnail, decoded small.
            ClippingRectangle {
                anchors.fill: parent
                visible: root.icon.startsWith("file://")
                radius: Surfaces.inner(Tokens.appearance.rounding.normal, Tokens.appearance.spacing.smaller)
                color: Surfaces.tonal

                Image {
                    id: thumb
                    anchors.fill: parent
                    source: parent.visible ? root.icon : ""
                    sourceSize.width: 80
                    sourceSize.height: 80
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                    opacity: thumb.status === Image.Ready ? 1 : 0

                    Behavior on opacity {
                        Anim { type: Anim.Reveal }
                    }
                }

                // The preview can fail (image selection read while the source
                // went away); fall back to a generic icon.
                MaterialIcon {
                    anchors.centerIn: parent
                    visible: thumb.status === Image.Error
                    text: "image"
                    color: Theme.on_surface_variant
                }
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: Tokens.appearance.spacing.tiny

            StyledText {
                Layout.fillWidth: true
                // Matched letters in bold primary; on the selected row the
                // whole title is already primary, so the bold carries it.
                textFormat: Text.StyledText
                text: Fuzzy.highlight(root.title, root.titleIndices ? root.titleIndices.split(",").map(Number) : [], Theme.primary)
                color: !root.actionable ? Theme.on_surface_variant : root.selected ? Theme.primary : Theme.on_surface
                font.pointSize: Tokens.appearance.fontSize.small
                font.weight: Font.Medium
                elide: Text.ElideRight
                maximumLineCount: 1
            }

            StyledText {
                Layout.fillWidth: true
                text: root.subtitle
                color: Theme.on_surface_variant
                font.pointSize: Tokens.appearance.fontSize.smaller
                elide: Text.ElideRight
                maximumLineCount: 1
                visible: text.length > 0
            }
        }

        Row {
            visible: root.running !== ""
            spacing: Tokens.appearance.spacing.tiny

            Repeater {
                model: root.running === "" ? [] : root.running.split(",")

                AgentIcon {
                    required property string modelData
                    kind: modelData
                    size: Tokens.size.glyph
                }
            }
        }

        BranchChip {
            branch: root.branch
        }
    }
}
