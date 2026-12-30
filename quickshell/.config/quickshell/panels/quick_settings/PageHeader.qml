pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts

import qs.components
import qs.style

// Sub-page header: back, title, extra items, radio switch.
RowLayout {
    id: root

    property string title
    property bool checked: false
    property bool switchEnabled: true
    // Items placed between the title and the switch.
    default property alias trailing: extras.data

    signal back()
    signal toggled()

    spacing: Tokens.appearance.spacing.extraSmall

    IconButton {
        icon: "arrow_back"
        label: qsTr("Back")
        onClicked: root.back()
    }

    StyledText {
        text: root.title
        font.pointSize: Tokens.appearance.fontSize.normal
        font.weight: Font.Medium
    }

    Row {
        id: extras

        Layout.alignment: Qt.AlignVCenter
        spacing: Tokens.appearance.spacing.smaller
    }

    Item {
        Layout.fillWidth: true
    }

    StyledSwitch {
        Layout.preferredWidth: 40
        Layout.preferredHeight: 24
        Layout.rightMargin: Tokens.appearance.spacing.tiny
        uiName: qsTr("Toggle %1").arg(root.title)
        checked: root.checked
        enabled: root.switchEnabled
        onToggled: root.toggled()
    }
}
