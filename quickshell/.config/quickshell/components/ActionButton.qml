import QtQuick

import qs.components
import qs.style
import qs.style.motions

// A picker's main action: the one solid pill in the footer (Apply, Open).
Rectangle {
    id: root

    property string icon: ""
    property string text: ""
    // Something it started is still running: the icon pulses.
    property bool busy: false

    signal clicked

    implicitHeight: 40
    implicitWidth: row.implicitWidth + 2 * Tokens.appearance.padding.larger + 8
    radius: Tokens.appearance.rounding.full
    color: Theme.primary
    opacity: root.enabled ? 1 : 0.38

    Accessible.role: Accessible.Button
    Accessible.name: root.text

    Row {
        id: row
        anchors.centerIn: parent
        spacing: 6

        MaterialIcon {
            id: glyph
            anchors.verticalCenter: parent.verticalCenter
            text: root.busy ? "progress_activity" : root.icon
            fill: 1
            color: Theme.on_primary
            font.pointSize: Tokens.appearance.fontSize.normal

            // The same scale pulse as the dictation widget.
            PulseMotion {
                running: root.busy
                period: Tokens.appearance.animDurations.pulse * 2
                onStepped: k => glyph.scale = 1 - 0.18 * k
                onRunningChanged: if (!running) glyph.scale = 1
            }
        }
        StyledText {
            anchors.verticalCenter: parent.verticalCenter
            text: root.text
            color: Theme.on_primary
            font.pointSize: Tokens.appearance.fontSize.small
            font.weight: Font.DemiBold
        }
    }

    StateLayer {
        radius: Tokens.appearance.rounding.full
        effectColor: Theme.on_primary
        onClicked: root.clicked()
    }
}
