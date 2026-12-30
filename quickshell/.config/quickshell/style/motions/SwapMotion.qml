import QtQuick

Behavior {
    id: root
    property var item

    SequentialAnimation {
        // Fade out
        Anim {
            target: item
            property: "opacity"
            to: 0
            type: Anim.Fade
        }

        // Instant swap
        PropertyAction {
        }

        // Fade in
        Anim {
            target: item
            property: "opacity"
            to: 1
            type: Anim.Fade
        }
    }
}
