pragma ComponentBehavior: Bound

import QtQuick
import qs.style
import qs.style.motions

Text {
    id: root

    // Off while a pulse drives the colour (BeepMotion).
    property bool smoothColor: true
    color: Theme.on_surface

    renderType: Text.NativeRendering
    textFormat: Text.PlainText
    font.family: Tokens.appearance.fontFamily.sans
    font.pointSize: Tokens.appearance.fontSize.small

    Behavior on color {
        enabled: root.smoothColor

        Anim {
            type: Anim.Tint
        }
    }
}
