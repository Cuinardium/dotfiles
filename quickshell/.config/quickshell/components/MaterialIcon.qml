
import QtQuick
import qs.style

StyledText {
    id: root
    property real fill

    // NativeRendering breaks glyphs when scaled or at an angle (quarter turns
    // are fine). QtRendering keeps them whole but draws them a bit differently,
    // so it is only for while this icon or an ancestor is like that.
    readonly property bool _transformed: {
        for (let item = root; item; item = item.parent) {
            if (Math.abs(item.rotation % 90) > 0.001 || Math.abs(item.scale - 1) > 0.001)
                return true;
        }
        return false;
    }

    font.family: Tokens.appearance.fontFamily.material
    font.pointSize: Tokens.appearance.fontSize.large
    font.variableAxes: ({
            FILL: fill.toFixed(1),
            opsz: fontInfo.pixelSize,
            wght: fontInfo.weight
        })

    renderType: root._transformed ? Text.QtRendering : Text.NativeRendering
    // QtRendering sits half a pixel above NativeRendering. Padding moves the
    // glyph in local coordinates, so it also stays centred while rotating.
    topPadding: root._transformed ? 0.5 : 0
    bottomPadding: root._transformed ? -0.5 : 0
    font.kerning: true
}
