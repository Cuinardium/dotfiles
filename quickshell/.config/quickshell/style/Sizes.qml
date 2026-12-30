import QtQuick

// How tall things are, by what they are.
QtObject {
    id: root

    readonly property int counter: root._size(14) // over a corner of an icon
    readonly property int badge: root._size(18)
    readonly property int tag: root._size(22) // an icon and a word
    readonly property int menuRow: root._size(30)
    readonly property int row: root._size(36)
    readonly property int resultRow: root._size(56)
    readonly property int card: root._size(72)
    readonly property int tile: root._size(104) // a picture with its name below
    readonly property int textBox: root._size(232) // several lines, and its own controls

    // Buttons and fields: in a line of text, inside a card, anywhere, and a
    // panel's main ones.
    readonly property int controlTiny: root._size(24)
    readonly property int controlSmall: root._size(28)
    readonly property int control: root._size(36)
    readonly property int controlLarge: root._size(44)
    readonly property int chip: root._size(32)
    // The row of controls under a picker.
    readonly property int footer: root._size(40)

    readonly property int bar: root._size(40)
    readonly property int barPill: root._size(32)

    // Pictures inside a row.
    readonly property int glyph: root._size(16)
    readonly property int thumbnail: root._size(40)
    readonly property int picture: root._size(48)

    // How wide the panels at the side are, and the dialogs.
    readonly property int sidePanel: Math.round(320 * Math.max(1, StyleConfig.textSize))
    readonly property int dialog: Math.round(400 * Math.max(1, StyleConfig.textSize))

    // Even, so that things centre on whole pixels. Only part of the growth in
    // text: there is air around it already.
    function _size(base: int): int {
        return 2 * Math.round(base * StyleConfig.density * (1 + 0.75 * Math.max(0, StyleConfig.textSize - 1)) / 2);
    }
}
