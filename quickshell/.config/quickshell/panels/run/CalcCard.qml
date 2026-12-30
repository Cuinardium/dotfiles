import QtQuick

import qs.components
import qs.services.launcher
import qs.style

// Calc mode: the expression, and its result large.
Rectangle {
    id: root

    readonly property var row: Launcher.results[0] ?? null
    readonly property bool ok: !!root.row?.activate

    signal clicked

    implicitHeight: lines.implicitHeight + 2 * Tokens.appearance.spacing.larger
    radius: Tokens.appearance.rounding.normal
    color: Surfaces.card

    Column {
        id: lines

        anchors.left: parent.left
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        anchors.margins: Tokens.appearance.padding.larger
        spacing: Tokens.appearance.spacing.tiny

        StyledText {
            width: parent.width
            horizontalAlignment: Text.AlignRight
            text: root.row?.subtitle || " "
            color: Theme.on_surface_variant
            font.pointSize: Tokens.appearance.fontSize.normal
            elide: Text.ElideLeft
        }
        StyledText {
            width: parent.width
            horizontalAlignment: Text.AlignRight
            text: root.ok ? "= " + root.row.title : Launcher.query.trim() === "" ? "0" : root.row?.title ?? ""
            color: root.ok ? Theme.primary : Qt.alpha(Theme.on_surface_variant, Surfaces.dimOpacity)
            font.pointSize: root.ok || Launcher.query.trim() === "" ? Tokens.appearance.fontSize.display : Tokens.appearance.fontSize.larger
            font.weight: Font.DemiBold
            fontSizeMode: Text.HorizontalFit
            minimumPointSize: Tokens.appearance.fontSize.normal
            // Fixed: an error in smaller type must not move the expression.
            height: Math.round(Tokens.appearance.fontSize.display * 1.55)
            verticalAlignment: Text.AlignVCenter
        }
    }

    StateLayer {
        radius: root.radius
        effectColor: Theme.primary
        enabled: root.ok
        uiName: "Copy result"
        onClicked: root.clicked()
    }
}
