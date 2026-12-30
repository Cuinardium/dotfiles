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

        readonly property var emphasized: [0.05, 0, 2.0 / 15.0, 0.06, 1.0 / 6.0, 0.4, 5.0 / 24.0, 0.82, 0.25, 1, 1, 1]
        readonly property var standard: [0.2, 0, 0, 1, 1, 1]
        readonly property var standardAccel: [0.3, 0, 1, 1, 1, 1]
        readonly property var standardDecel: [0, 0, 0, 1, 1, 1]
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

    component SpacingTokens: QtObject {
        readonly property int smaller: 8
        readonly property int small: 12
        readonly property int normal: 16
        readonly property int large: 20
        readonly property int larger: 24
    }

    component PaddingTokens: QtObject {
        readonly property int smaller: 5
        readonly property int small: 7
        readonly property int medium: 9
        readonly property int normal: 10
        readonly property int large: 12
        readonly property int larger: 15
    }

    component FontSizeTokens: QtObject {
        readonly property int smaller: 11
        readonly property int small: 12
        readonly property int normal: 13
        readonly property int large: 15
        readonly property int larger: 18
        readonly property int extraLarge: 28
    }

    component FontFamilyTokens: QtObject {
        readonly property string sans: "Geist"
        readonly property string material: "Material Symbols Outlined"
    }

    component AnimDurationTokens: QtObject {
        id: durations

        readonly property int small: _ms(200)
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

    readonly property AppearanceGroup appearance: AppearanceGroup {}
}
