pragma Singleton
pragma ComponentBehavior: Bound
import QtQuick
import Quickshell

Singleton {
    id: root

    // =========================================================================
    // APPEARANCE TYPES
    // =========================================================================

    component CurveTokens: QtObject {
        readonly property bool calm: StyleConfig.motion !== "lively"
        readonly property var _calmSpatial: [0.27, 1.06, 0.18, 1, 1, 1]

        readonly property var standard: [0.2, 0, 0, 1, 1, 1]
        readonly property var fastSpatial: calm ? _calmSpatial : [0.42, 1.67, 0.21, 0.9, 1, 1]
        readonly property var defaultSpatial: calm ? _calmSpatial : [0.38, 1.21, 0.22, 1, 1, 1]
        readonly property var slowSpatial: calm ? _calmSpatial : [0.39, 1.29, 0.35, 0.98, 1, 1]
        readonly property var fastEffects: [0.31, 0.94, 0.34, 1, 1, 1]
        readonly property var defaultEffects: [0.34, 0.8, 0.34, 1, 1, 1]
        readonly property var slowEffects: [0.34, 0.88, 0.34, 1, 1, 1]
    }

    component RoundingTokens: QtObject {
        readonly property int extraSmall: Math.round(5 * StyleConfig.roundness)
        readonly property int small: Math.round(12 * StyleConfig.roundness)
        readonly property int normal: Math.round(17 * StyleConfig.roundness)
        readonly property int large: Math.round(25 * StyleConfig.roundness)
        readonly property int full: StyleConfig.roundness > 0 ? 1000 : 0
    }

    // Between things.
    component SpacingTokens: QtObject {
        readonly property int tiny: root._gap(2)
        readonly property int extraSmall: root._gap(4)
        readonly property int snug: root._gap(6)
        readonly property int smaller: root._gap(8)
        readonly property int small: root._gap(12)
        readonly property int normal: root._gap(16)
        readonly property int large: root._gap(20)
        readonly property int larger: root._gap(24)
    }

    // Between a thing and its own edge.
    component PaddingTokens: QtObject {
        readonly property int smaller: root._gap(5)
        readonly property int small: root._gap(7)
        readonly property int medium: root._gap(9)
        readonly property int normal: root._gap(10)
        readonly property int large: root._gap(12)
        readonly property int larger: root._gap(15)
    }

    component FontSizeTokens: QtObject {
        readonly property real tiny: root._text(9)
        readonly property real smaller: root._text(11)
        readonly property real small: root._text(12)
        readonly property real normal: root._text(13)
        readonly property real large: root._text(15)
        readonly property real larger: root._text(18)
        readonly property real heading: root._text(24)
        readonly property real extraLarge: root._text(28)
        readonly property real display: root._text(34)
    }

    component FontFamilyTokens: QtObject {
        readonly property string sans: "Geist"
        readonly property string material: "Material Symbols Outlined"
    }

    component AnimDurationTokens: QtObject {
        id: durations

        readonly property int normal: _ms(400)
        readonly property int large: _ms(600)
        readonly property int fastSpatial: _moving(350)
        readonly property int defaultSpatial: _moving(500)
        readonly property int slowSpatial: _moving(650)
        readonly property int fastEffects: _ms(150)
        readonly property int defaultEffects: _ms(200)
        readonly property int slowEffects: _ms(300)
        // Half a beat of a "busy" pulse.
        readonly property int pulse: _ms(650)

        // Never 0: whatever waits for the animation to end needs one to run.
        function _ms(base: int): int {
            return Math.max(1, Math.round(base / StyleConfig.speed));
        }

        function _moving(base: int): int {
            return StyleConfig.motion === "reduced" ? 1 : durations._ms(base);
        }
    }

    component AppearanceGroup: QtObject {
        property CurveTokens curves: CurveTokens {}
        property RoundingTokens rounding: RoundingTokens {}
        property SpacingTokens spacing: SpacingTokens {}
        property PaddingTokens padding: PaddingTokens {}
        property FontSizeTokens fontSize: FontSizeTokens {}
        property FontFamilyTokens fontFamily: FontFamilyTokens {}
        property AnimDurationTokens animDurations: AnimDurationTokens {}
    }

    readonly property Sizes size: Sizes {}

    function _gap(base: int): int {
        return Math.round(base * StyleConfig.density);
    }

    function _text(base: int): real {
        return Math.round(base * StyleConfig.textSize * 2) / 2;
    }

    readonly property AppearanceGroup appearance: AppearanceGroup {}
}
