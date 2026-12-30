pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Services.SystemTray
import Quickshell.Widgets

import qs.style
import qs.style.motions

// Tray icons as round tiles: one row of icons when collapsed, a labelled grid
// when expanded. The height animates between the two; tiles past the first row
// are simply clipped while collapsed.
Item {
    id: root

    property var items: []
    property bool expanded: false
    // How a tile names its item (shown under the icon when expanded).
    property var labelFor: item => item.title || item.id

    readonly property int collapsedColumns: 6
    readonly property int expandedColumns: 3

    readonly property int columns: root.expanded ? root.expandedColumns : root.collapsedColumns
    readonly property real cellWidth: root.width / root.columns
    readonly property real cellHeight: root.expanded ? Tokens.size.control + Tokens.size.glyph + Tokens.appearance.spacing.snug : Tokens.size.control
    readonly property int rowCount: Math.ceil(root.items.length / root.columns)

    // Left click activated an item (usually: its window was raised).
    signal itemActivated(var item)
    // The item's menu should open, hanging from `tile` (the whole cell, so an
    // expanded tile's label stays visible).
    signal menuRequested(Item tile, var item)

    implicitHeight: root.expanded ? root.rowCount * root.cellHeight : (root.items.length > 0 ? Tokens.size.control : 0)
    clip: true

    // Growing or shrinking on its own.
    readonly property bool resizing: resizeAnim.running

    Behavior on implicitHeight {
        Anim { id: resizeAnim; type: Anim.Resize }
    }

    Grid {
        id: grid

        width: root.width
        columns: root.columns

        move: Transition {
            Anim {
                properties: "x,y"
                type: Anim.Reflow
            }
        }

        Repeater {
            model: ScriptModel {
                values: root.items
            }

            delegate: Item {
                id: cell

                required property var modelData

                readonly property bool passive: cell.modelData.status === Status.Passive
                readonly property bool attention: cell.modelData.status === Status.NeedsAttention
                readonly property string label: root.labelFor(cell.modelData)

                width: root.cellWidth
                height: root.cellHeight

                Accessible.role: Accessible.Button
                Accessible.name: cell.label

                Item {
                    id: tile

                    anchors.horizontalCenter: parent.horizontalCenter
                    width: Tokens.size.control
                    height: Tokens.size.control
                    opacity: cell.passive ? Surfaces.dimOpacity : 1

                    Rectangle {
                        anchors.fill: parent
                        radius: Tokens.appearance.rounding.full
                        color: Surfaces.tonal
                    }

                    IconImage {
                        anchors.centerIn: parent
                        implicitSize: Tokens.size.controlTiny - Tokens.appearance.spacing.extraSmall
                        source: cell.modelData.icon
                        mipmap: true
                    }

                    Rectangle {
                        id: dot

                        anchors.top: parent.top
                        anchors.right: parent.right
                        anchors.margins: Tokens.appearance.spacing.tiny
                        width: 8
                        height: 8
                        radius: height / 2
                        visible: cell.attention
                        color: Theme.tertiary

                        BeepMotion {
                            running: cell.attention
                            target: dot
                            fromColor: Theme.tertiary
                            toColor: Theme.error
                        }
                    }

                    StateLayer {
                        anchors.fill: parent
                        radius: Tokens.appearance.rounding.full
                        effectColor: Theme.primary
                        acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
                        uiName: cell.label

                        onClicked: mouse => {
                            const item = cell.modelData;
                            if (mouse.button === Qt.MiddleButton) {
                                item.secondaryActivate();
                            } else if (mouse.button === Qt.RightButton || (item.onlyMenu && item.hasMenu)) {
                                if (item.hasMenu)
                                    root.menuRequested(cell, item);
                            } else {
                                item.activate();
                                root.itemActivated(item);
                            }
                        }

                        onWheeled: wheel => {
                            const horizontal = wheel.angleDelta.x !== 0 && wheel.angleDelta.y === 0;
                            cell.modelData.scroll(horizontal ? wheel.angleDelta.x : wheel.angleDelta.y, horizontal);
                        }
                    }
                }

                StyledText {
                    anchors.top: tile.bottom
                    anchors.topMargin: Tokens.appearance.spacing.tiny
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: root.cellWidth - 2 * Tokens.appearance.spacing.tiny
                    horizontalAlignment: Text.AlignHCenter
                    text: cell.label
                    color: Theme.on_surface_variant
                    font.pointSize: Tokens.appearance.fontSize.smaller
                    elide: Text.ElideRight
                    opacity: root.expanded ? (cell.passive ? Surfaces.dimOpacity : 1) : 0

                    Behavior on opacity {
                        Anim { type: Anim.Fade }
                    }
                }
            }
        }
    }
}
