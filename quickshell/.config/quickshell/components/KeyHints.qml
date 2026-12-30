pragma ComponentBehavior: Bound
import QtQuick

import qs.components
import qs.style

// What the keys do right now, as small keycaps: [{ keys: ["↵"], label: "open" }].
// Centered; wraps instead of running past a narrow panel.
Item {
    id: root

    required property var hints

    implicitHeight: flow.implicitHeight

    // Unwrapped width, to center the Flow (which only aligns left).
    readonly property real lineWidth: {
        let w = 0;
        for (let i = 0; i < repeater.count; i++)
            w += (repeater.itemAt(i)?.implicitWidth ?? 0) + (i > 0 ? flow.spacing : 0);
        return Math.ceil(w);
    }

    Flow {
        id: flow
        anchors.horizontalCenter: parent.horizontalCenter
        width: Math.min(root.lineWidth, root.width)
        spacing: Tokens.appearance.spacing.normal

        Repeater {
            id: repeater
            model: root.hints

            Row {
                id: hint
                required property var modelData
                spacing: Tokens.appearance.spacing.extraSmall

                Row {
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: Tokens.appearance.spacing.tiny

                    Repeater {
                        model: hint.modelData.keys

                        Rectangle {
                            id: cap
                            required property string modelData
                            width: Math.max(height, capText.implicitWidth + 2 * Tokens.appearance.padding.smaller)
                            height: Tokens.size.badge
                            radius: Tokens.appearance.rounding.extraSmall
                            color: Surfaces.neutral
                            border.width: 1
                            border.color: Surfaces.divider

                            StyledText {
                                id: capText
                                anchors.centerIn: parent
                                text: cap.modelData
                                color: Theme.on_surface
                                font.pointSize: Tokens.appearance.fontSize.tiny
                                font.weight: Font.Medium
                            }
                        }
                    }
                }
                StyledText {
                    anchors.verticalCenter: parent.verticalCenter
                    text: hint.modelData.label
                    color: Theme.on_surface_variant
                    font.pointSize: Tokens.appearance.fontSize.smaller
                }
            }
        }
    }
}
