import QtQuick

import qs.components
import qs.services
import qs.style

// An agent kind's glyph (claude, opencode, pi), centred on its ink: Nerd Font
// glyphs don't sit in the middle of their advance box.
Item {
    id: root

    required property string kind
    property color color: Theme.primary
    property real size: Tokens.size.glyph

    implicitWidth: root.size + 3
    implicitHeight: root.size + 3

    TextMetrics {
        id: ink
        font: glyph.font
        text: glyph.text
    }
    FontMetrics {
        id: metrics
        font: glyph.font
    }

    Text {
        id: glyph
        anchors.centerIn: parent
        anchors.horizontalCenterOffset: ink.advanceWidth / 2 - (ink.tightBoundingRect.x + ink.tightBoundingRect.width / 2)
        anchors.verticalCenterOffset: glyph.height / 2 - (metrics.ascent + ink.tightBoundingRect.y + ink.tightBoundingRect.height / 2)
        text: Agents.iconFor(root.kind, "")
        color: root.color
        textFormat: Text.PlainText
        // Named explicitly, as in AgentGlyph: fallback can pick a "Mono" one.
        font.family: "Symbols Nerd Font"
        font.pointSize: root.size * 0.75
    }
}
