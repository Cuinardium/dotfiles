import QtQuick

import qs.style.motions

// Slides its content open and shut under what it belongs to.
Item {
    id: root

    property bool open: false
    // Its height is moving by itself: whoever follows it must not animate too.
    readonly property bool resizing: resizeAnim.running

    default property alias content: column.data
    property alias topPadding: column.topPadding
    property alias bottomPadding: column.bottomPadding

    implicitHeight: root.open ? column.implicitHeight : 0
    clip: true
    // From the moment it opens: hidden it has no width, and a Column skips what
    // has none, so there would be no height to open to.
    visible: root.open || root.implicitHeight > 0

    Behavior on implicitHeight {
        Anim {
            id: resizeAnim
            type: Anim.Resize
        }
    }

    Column {
        id: column
        width: parent.width
    }
}
