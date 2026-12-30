import QtQuick
import qs.style
import qs.style.motions
import qs.components
import qs

Item {
    id: root

    implicitWidth: Tokens.size.barPill
    implicitHeight: Tokens.size.barPill

    // Estado del menú
    readonly property bool menuOpen: ShellState.openPanel === "power"

    // El botón en la barra
    Rectangle {
        anchors.fill: parent
        radius: Tokens.appearance.rounding.full
        color: root.menuOpen ? Surfaces.activeTint(Theme.error) : Surfaces.pill.color

        Behavior on color {
            Anim { type: Anim.Tint }
        }

        MaterialIcon {
            anchors.centerIn: parent
            text: "power_settings_new"
            color: root.menuOpen ? Theme.error : Theme.primary
            fill: root.menuOpen ? 1 : 0

            Behavior on color {
                Anim { type: Anim.Tint }
            }
        }

        StateLayer {
            anchors.fill: parent
            radius: Tokens.appearance.rounding.full
            uiName: "Power menu"
            onClicked: ShellState.toggle("power")
        }
    }
}
