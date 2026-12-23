pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts

import qs.components
import qs.style
import qs.services.launcher
import qs

// Results above, search pill under them (next to the screen edge the panel
// grows from), then the modes and what the keys do. Each mode shows its
// results its own way: apps are a grid until something is typed, calc is one
// big number, the clipboard previews the selected entry, and an agent's first
// message replaces results and search with a text box. The views take whatever
// height the panel currently has, so they follow its resize animation.
Item {
    id: root

    // List transitions; the panel turns them off until it has slid in.
    property alias animate: list.animate

    readonly property bool prompting: Launcher.mode === "agents" && AgentsLaunch.step === "prompt"
    readonly property bool calculating: Launcher.mode === "calc"
    readonly property bool clipboard: Launcher.mode === "clipboard"
    readonly property bool listing: !root.prompting && !root.calculating && !Launcher.grid
    // What the search field's keys drive.
    readonly property Item view: Launcher.grid ? grid : list

    readonly property real searchGap: Tokens.appearance.spacing.small
    readonly property real footerGap: Tokens.appearance.spacing.smaller
    readonly property real searchHeight: root.searchGap + search.implicitHeight
    readonly property real footerHeight: root.footerGap + footer.implicitHeight

    // What the panel sizes itself to.
    readonly property real wantedHeight: root.footerHeight + (root.prompting ? prompt.implicitHeight
        : root.searchHeight + (Launcher.grid ? grid.wantedHeight
            : root.calculating ? calc.implicitHeight
            : root.clipboard ? Math.max(list.wantedHeight, 280)
            : list.wantedHeight))
    readonly property real maxHeight: root.footerHeight + root.searchHeight + list.maxHeight

    readonly property var hints: {
        if (root.prompting)
            return [{ keys: ["⇧", "↵"], label: qsTr("new line") }, { keys: ["↵"], label: qsTr("launch") }];
        switch (Launcher.mode) {
        case "agents":
            return [{ keys: ["ctrl", "←", "→"], label: qsTr("agent") }, { keys: ["↵"], label: qsTr("choose") }];
        case "clipboard":
        case "calc":
            return [{ keys: ["↵"], label: qsTr("copy") }];
        default:
            // The calc row in apps mode copies instead of opening.
            return [{ keys: ["↵"], label: Launcher.results[root.view.currentIndex]?.key === "calc" ? qsTr("copy") : qsTr("open") }];
        }
    }

    function focusInput(): void {
        if (root.prompting)
            prompt.focusInput();
        else
            search.focusInput();
    }

    onPromptingChanged: root.focusInput()

    Connections {
        target: Launcher
        function onCleared() {
            search.text = "";
            prompt.text = "";
            root.view.reset();
            root.focusInput();
        }
        function onTyped(text) {
            if (root.prompting)
                prompt.text = text;
            else
                search.text = text;
        }
    }

    Binding {
        target: Launcher
        property: "selected"
        value: root.prompting || root.calculating ? 0 : root.view.currentIndex
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 0

        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true
            visible: !root.prompting

            AppGrid {
                id: grid
                anchors.fill: parent
                active: Launcher.grid
                visible: Launcher.grid
                onActivated: index => Launcher.activate(index)
            }

            ResultList {
                id: list
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                anchors.left: parent.left
                width: root.clipboard ? Math.floor(parent.width * 0.54) : parent.width
                active: root.listing
                visible: root.listing
                emptyText: root.clipboard && Launcher.query === "" ? qsTr("Clipboard is empty") : qsTr("No results")
                onActivated: index => Launcher.activate(index)
            }

            ClipPreview {
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                anchors.right: parent.right
                anchors.left: list.right
                anchors.leftMargin: Tokens.appearance.spacing.small
                visible: root.clipboard && list.count > 0
                entry: root.clipboard ? Launcher.results[list.currentIndex]?.preview ?? null : null
            }

            CalcCard {
                id: calc
                anchors.fill: parent
                visible: root.calculating
                onClicked: Launcher.activate(0)
            }
        }

        SearchField {
            id: search
            visible: !root.prompting
            Layout.fillWidth: true
            Layout.preferredHeight: implicitHeight
            Layout.topMargin: root.searchGap
            view: root.view
            onModeKey: step => tabs.cycle(step)
        }

        PromptBox {
            id: prompt
            visible: root.prompting
            Layout.fillWidth: true
            Layout.fillHeight: true
            onModeKey: step => tabs.cycle(step)
        }

        RowLayout {
            id: footer
            Layout.fillWidth: true
            Layout.fillHeight: false
            Layout.topMargin: root.footerGap

            ModeTabs {
                id: tabs
                onPicked: root.focusInput()
            }
            Item {
                Layout.fillWidth: true
            }
            KeyHints {
                Layout.preferredWidth: lineWidth
                Layout.rightMargin: Tokens.appearance.padding.small
                hints: root.hints
            }
        }
    }
}
