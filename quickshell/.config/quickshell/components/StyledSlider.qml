pragma ComponentBehavior: Bound
import QtQuick
import qs.style
import qs.style.motions

// Thin slider for 0..1 values. `value` is bound by the owner; drags and the
// wheel only ask for a new one through `moved`.
Item {
    id: root

    property real value: 0
    property real wheelStep: 0.02
    property color accent: Theme.primary
    // See StateLayer.uiName.
    property string uiName: ""

    signal moved(real value)

    readonly property real handleSize: 14
    readonly property real clampedValue: Math.max(0, Math.min(root.value, 1))

    implicitWidth: 120
    implicitHeight: 24

    Accessible.role: Accessible.Slider

    function valueAt(x: real): real {
        const span = root.width - root.handleSize;
        return Math.max(0, Math.min((x - root.handleSize / 2) / span, 1));
    }

    Rectangle {
        id: track

        anchors.verticalCenter: parent.verticalCenter
        x: root.handleSize / 2
        width: root.width - root.handleSize
        height: 4
        radius: height / 2
        color: Surfaces.track(root.accent)

        Rectangle {
            width: track.width * root.clampedValue
            height: parent.height
            radius: parent.radius
            color: root.accent
        }
    }

    Rectangle {
        id: handle

        anchors.verticalCenter: parent.verticalCenter
        x: track.width * root.clampedValue
        width: root.handleSize
        height: root.handleSize
        radius: root.handleSize / 2
        color: root.accent
        scale: mouseArea.pressed ? 1.2 : mouseArea.containsMouse ? 1.1 : 1

        Behavior on scale {
            Anim { type: Anim.Highlight }
        }
    }

    MouseArea {
        id: mouseArea

        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        preventStealing: true

        onPressed: mouse => root.moved(root.valueAt(mouse.x))
        onPositionChanged: mouse => {
            if (pressed)
                root.moved(root.valueAt(mouse.x));
        }
        onWheel: wheel => {
            if (wheel.angleDelta.y === 0)
                return;
            const step = wheel.angleDelta.y > 0 ? root.wheelStep : -root.wheelStep;
            root.moved(Math.max(0, Math.min(root.clampedValue + step, 1)));
        }
    }
}
