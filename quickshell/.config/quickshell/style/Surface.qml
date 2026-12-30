import QtQuick

// One kind of background; see Surfaces.
QtObject {
    property color color
    property real radius
    property color borderColor: Qt.alpha(Theme.outline, 0.2)
}
