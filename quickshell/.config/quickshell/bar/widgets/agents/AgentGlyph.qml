pragma ComponentBehavior: Bound

import QtQuick

import qs.components
import qs.services
import qs.style
import qs.style.motions

// One running agent in the bar: its icon, coloured by what it is doing.
//   working -> primary, breathing (the busy pulse)
//   waiting -> BeepMotion: it needs you
//   done    -> tertiary, until you look at it (then idle)
//   error   -> error
//   idle    -> outline
// Left click focuses it, middle click closes it.
Item {
    id: root

    required property var modelData
    // The model keeps the first object it saw per address; read the live one.
    readonly property var agent: Agents.agents.find(a => a.address === root.modelData.address) ?? root.modelData
    readonly property string agentState: root.agent.state
    readonly property int slot: 24

    readonly property color stateColor: {
        switch (root.agentState) {
        case "working":
        case "waiting":
            return Theme.primary;
        case "done":
            return Theme.tertiary;
        case "error":
            return Theme.error;
        default:
            return Theme.outline;
        }
    }

    signal menuRequested()

    // Grows from nothing on entry; the pill's width animates with it.
    property bool entered: false
    Component.onCompleted: entered = true

    implicitHeight: 32
    implicitWidth: root.entered ? root.slot : 0

    Behavior on implicitWidth {
        Anim { type: Anim.DefaultSpatial }
    }

    Accessible.role: Accessible.Button
    Accessible.name: `${root.agent.name} ${Agents.stateText(root.agentState)}`

    StateLayer {
        anchors.centerIn: parent
        width: root.slot
        height: root.slot
        effectColor: Theme.primary
        radius: Tokens.appearance.rounding.full
        acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton

        onClicked: mouse => {
            if (mouse.button === Qt.RightButton)
                root.menuRequested();
            else if (mouse.button === Qt.MiddleButton)
                Agents.close(root.agent);
            else
                Agents.focus(root.agent);
        }
    }

    // Nerd font glyphs don't sit in the middle of their advance box; centre
    // the ink itself so every icon lines up with the robot.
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

        text: root.agent.icon
        color: root.stateColor
        textFormat: Text.PlainText
        // Named explicitly: left to fallback, Qt can pick a "Nerd Font Mono"
        // variant, which squeezes icons into one text cell.
        font.family: "Symbols Nerd Font"
        font.pixelSize: 17
        scale: root.entered ? 1 : 0.5

        Behavior on scale {
            enabled: root.agentState !== "working"
            Anim { type: Anim.DefaultSpatial }
        }
        Behavior on color {
            enabled: root.agentState !== "waiting"
            Anim { type: Anim.StandardSmall }
        }
    }

    BeepMotion {
        running: root.agentState === "waiting"
        target: glyph

        // BeepMotion writes the colour directly when it stops, which drops the
        // binding; put it back once the reset has run.
        onRunningChanged: {
            if (!running)
                Qt.callLater(() => glyph.color = Qt.binding(() => root.stateColor));
        }
    }

    // The busy pulse from VocalinuxWidget, on scale.
    SequentialAnimation {
        running: root.agentState === "working"
        loops: Animation.Infinite

        onRunningChanged: {
            if (!running)
                glyph.scale = Qt.binding(() => root.entered ? 1 : 0.5);
        }

        NumberAnimation {
            target: glyph
            property: "scale"
            to: 0.82
            duration: Tokens.appearance.animDurations.expressiveSlowSpatial
            easing.type: Easing.InOutSine
        }
        NumberAnimation {
            target: glyph
            property: "scale"
            to: 1
            duration: Tokens.appearance.animDurations.expressiveSlowSpatial
            easing.type: Easing.InOutSine
        }
    }
}
