pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts

import qs.components
import qs.style
import qs.services.launcher
import qs

// Results above, search pill at the bottom (next to the screen edge the panel
// grows from), key hints under it. The list takes whatever height the panel
// currently has, so it follows the panel's resize animation.
Item {
    id: root

    readonly property real searchGap: Tokens.appearance.spacing.smaller
    readonly property real hintGap: Tokens.appearance.padding.small
    readonly property real chromeHeight: root.searchGap + search.implicitHeight + root.hintGap + hint.implicitHeight

    // What the panel sizes itself to.
    readonly property real wantedHeight: list.wantedHeight + root.chromeHeight
    readonly property real maxHeight: list.maxHeight + root.chromeHeight

    // List transitions; the panel turns them off until it has slid in.
    property alias animate: list.animate

    // The apps hint is also used for the calc row in apps mode, so it lives in
    // one place: `> agents` is the way into the agent picker from here.
    readonly property string appsHint: "↵ open   ·   = calculator   ·   ; clipboard   ·   > agents"

    readonly property var hints: ({
            apps: root.appsHint,
            calc: "↵ copy result   ·   ⌫ back to apps",
            clipboard: "↵ copy   ·   ⌫ back to apps",
            agents: AgentsLaunch.step === "prompt"
                ? "↑↓ mode   ·   ↵ launch   ·   ⌫ back to projects"
                : "↵ pick project (last one first)   ·   c|p|o <project>"
        })

    function focusInput(): void {
        search.focusInput();
    }

    Connections {
        target: Launcher
        function onCleared() {
            search.text = "";
            list.reset();
        }
        function onTyped(text) {
            search.text = text;
        }
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 0

        ResultList {
            id: list
            Layout.fillWidth: true
            Layout.fillHeight: true
            emptyText: Launcher.mode === "clipboard" && Launcher.query === "" ? "Clipboard is empty" : "No results"
            onActivated: index => Launcher.activate(index)
        }

        SearchField {
            id: search
            Layout.fillWidth: true
            Layout.preferredHeight: implicitHeight
            Layout.topMargin: root.searchGap
            list: list
        }

        StyledText {
            id: hint
            Layout.fillWidth: true
            Layout.topMargin: root.hintGap
            horizontalAlignment: Text.AlignHCenter
            // The calc row in apps mode copies instead of opening.
            text: Launcher.mode === "apps" && list.currentItem?.key === "calc" ? root.appsHint : root.hints[Launcher.mode] ?? ""
            color: Theme.on_surface_variant
            font.pointSize: Tokens.appearance.fontSize.smaller
            opacity: 0.8
        }
    }
}
