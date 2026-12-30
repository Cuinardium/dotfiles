pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Widgets
import Quickshell.Services.Notifications
import qs.style
import qs.style.motions
import qs.components

// Summary + body, with the `image` hint either as a square thumbnail on the
// right (avatars, album art) or full width underneath (screenshots).
ColumnLayout {
    id: root

    required property Notification notification
    // Toasts cap the body at a few lines; the panel shows all of it.
    property bool compact: false

    readonly property string imageSource: {
        const image = root.notification?.image ?? "";
        return image.startsWith("/") ? "file://" + image : image;
    }
    readonly property bool hasImage: root.imageSource !== "" && probe.status === Image.Ready
    // Decided from the decoded thumbnail's aspect ratio.
    readonly property bool wideImage: root.hasImage && probe.implicitWidth > probe.implicitHeight * 1.5

    spacing: Tokens.appearance.spacing.smaller

    RowLayout {
        Layout.fillWidth: true
        spacing: Tokens.appearance.spacing.small

        ColumnLayout {
            Layout.fillWidth: true
            Layout.alignment: Qt.AlignTop
            spacing: Tokens.appearance.spacing.tiny

            StyledText {
                Layout.fillWidth: true
                text: root.notification?.summary ?? ""
                color: Theme.on_surface
                font.pointSize: Tokens.appearance.fontSize.normal
                wrapMode: Text.Wrap
                maximumLineCount: root.compact ? 2 : 2147483647
                elide: Text.ElideRight
            }

            // May contain markup and links from the sender.
            StyledText {
                id: body
                Layout.fillWidth: true
                visible: text !== ""
                text: root.notification?.body ?? ""
                color: Theme.on_surface_variant
                linkColor: Theme.primary
                font.pointSize: Tokens.appearance.fontSize.small
                wrapMode: Text.Wrap
                textFormat: Text.StyledText
                maximumLineCount: root.compact ? 4 : 2147483647
                elide: Text.ElideRight

                onLinkActivated: link => Qt.openUrlExternally(link)

                // Text tracks hoveredLink on its own; this only swaps the cursor.
                HoverHandler {
                    enabled: body.hoveredLink !== ""
                    cursorShape: Qt.PointingHandCursor
                }
            }
        }

        ClippingRectangle {
            Layout.preferredWidth: Tokens.size.picture
            Layout.preferredHeight: Tokens.size.picture
            Layout.alignment: Qt.AlignTop
            visible: root.hasImage && !root.wideImage
            radius: Tokens.appearance.rounding.small
            color: Surfaces.tonal

            Image {
                id: probe
                anchors.fill: parent
                source: root.imageSource
                sourceSize.width: 96
                sourceSize.height: 96
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                mipmap: true
                opacity: probe.status === Image.Ready ? 1 : 0

                Behavior on opacity {
                    Anim { type: Anim.Reveal }
                }
            }
        }
    }

    ClippingRectangle {
        Layout.fillWidth: true
        Layout.preferredHeight: Math.min(120, width * probe.implicitHeight / Math.max(1, probe.implicitWidth))
        visible: root.wideImage
        radius: Tokens.appearance.rounding.small
        color: Surfaces.tonal

        Image {
            id: wide
            anchors.fill: parent
            source: root.wideImage ? root.imageSource : ""
            sourceSize.width: 640
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            mipmap: true
            opacity: wide.status === Image.Ready ? 1 : 0

            Behavior on opacity {
                Anim { type: Anim.Reveal }
            }
        }
    }
}
