pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts

import qs
import qs.components
import qs.style
import qs.style.motions
import qs.services

/**
 * Top to bottom: open slideshows (only when there are any), feed tabs, one
 * row of options (mode, interval, open), key hints. Windows open on the
 * focused monitor (slideshow's own default).
 *
 * Same model as the wallpaper picker: the panel holds the keyboard and every
 * key is an action. `area` says what the keys drive: the feed tabs ("feeds")
 * or the open slideshows above them ("cards").
 *
 * Feeds: ←→/hl or Tab/Shift+Tab switch feed, ↵ opens, m/M mode, [ ] interval,
 * c crop (fixed window aspect, image cropped to fill), ↑/k up to the open
 * slideshows. Cards: the window's own keys (n next, b back,
 * p/Space pause, s keep) plus x/Del close; ↑↓/jk move, ↓ past the last one
 * (or Tab) goes back to the feeds.
 *
 * Options follow the selected feed's defaults until touched; a value picked
 * here sticks across feeds (and opens) until the shell restarts.
 */
Item {
    id: root

    // List transitions; the panel turns them off until it has slid in.
    property bool animate: true

    property string area: "feeds"

    // --- feeds ----------------------------------------------------------------

    readonly property var feedNames: Slideshow.feeds.map(f => f.name)
    property string feedName: ""
    readonly property var selectedFeed: Slideshow.feeds.find(f => f.name === root.feedName) ?? null

    // Keeps the selection valid as feeds load or feeds.toml changes.
    function ensureFeed(): void {
        if (!root.selectedFeed && root.feedNames.length > 0)
            root.feedName = root.feedNames[0];
    }

    function cycleFeed(step: int): void {
        const n = root.feedNames.length;
        if (n === 0)
            return;
        const i = root.feedNames.indexOf(root.feedName);
        root.feedName = root.feedNames[((i < 0 ? 0 : i + step) % n + n) % n];
    }

    // --- options --------------------------------------------------------------

    readonly property var modes: ["floating", "pseudo", "tiled"]
    readonly property var intervalSteps: [2, 3, 5, 8, 10, 15, 20, 30, 45, 60, 90, 120, 180, 300, 600]

    // "" / 0 = not touched: follow the selected feed's default.
    property string pickedMode: ""
    property int pickedInterval: 0
    // -1 = not touched, else 0/1.
    property int pickedCrop: -1

    function feedInterval(feed: var): int {
        return Math.max(1, Math.round(feed?.interval_s ?? 0));
    }
    readonly property string mode: root.pickedMode || (root.selectedFeed?.mode ?? "")
    readonly property int interval: root.pickedInterval || root.feedInterval(root.selectedFeed)
    readonly property bool crop: root.pickedCrop >= 0 ? root.pickedCrop === 1 : (root.selectedFeed?.crop ?? false)

    function stepInterval(dir: int): void {
        const cur = root.interval;
        const steps = root.intervalSteps;
        const next = dir > 0 ? steps.find(s => s > cur) : steps.slice().reverse().find(s => s < cur);
        if (next !== undefined)
            root.pickedInterval = next;
    }

    function cycleMode(dir: int): void {
        const n = root.modes.length;
        const i = root.modes.indexOf(root.mode);
        root.pickedMode = root.modes[((i < 0 ? 0 : i + dir) % n + n) % n];
    }

    // Only what differs from this feed's defaults becomes a flag.
    function openSelected(): void {
        const f = root.selectedFeed;
        if (!f)
            return;
        const opts = {};
        if (root.mode && root.mode !== f.mode)
            opts.mode = root.mode;
        if (root.interval !== root.feedInterval(f))
            opts.interval = root.interval;
        if (root.crop !== (f.crop ?? false))
            opts.crop = root.crop;
        Slideshow.start(f.name, opts);
        ShellState.close("slideshow");
    }

    // --- open slideshows ------------------------------------------------------

    // Card keys: session ids, then "starting:<feed>:<at>" placeholders.
    // Reassigned only when the set changes, so the cards (and their
    // thumbnails) aren't rebuilt on every poll.
    property var cardKeys: []
    readonly property int sessionCount: Slideshow.sessions.length
    property int cardIndex: 0
    readonly property string currentSession: root.area === "cards" ? root.cardKeys[root.cardIndex] ?? "" : ""

    function syncCards(): void {
        const keys = Slideshow.sessions.map(s => s.id).concat(Slideshow.starting.map(p => `starting:${p.feed}:${p.at}`));
        if (keys.join("|") !== root.cardKeys.join("|"))
            root.cardKeys = keys;
        if (root.sessionCount === 0 && root.area === "cards")
            root.area = "feeds";
        root.cardIndex = Math.max(0, Math.min(root.cardIndex, root.sessionCount - 1));
    }

    Connections {
        target: Slideshow
        function onSessionsChanged() {
            root.syncCards();
        }
        function onStartingChanged() {
            root.syncCards();
        }
        function onFeedsChanged() {
            root.ensureFeed();
        }
        function onSelectRequested(feed) {
            if (root.feedNames.includes(feed)) {
                root.area = "feeds";
                root.feedName = feed;
            }
        }
    }

    function control(action: string): void {
        if (root.currentSession && !root.currentSession.startsWith("starting:"))
            Slideshow.control(root.currentSession, action);
    }

    // --- open / close ---------------------------------------------------------

    function reset(): void {
        root.area = "feeds";
        root.cardIndex = 0;
        root.syncCards();
        root.ensureFeed();
    }

    function focusInput(): void {
        root.forceActiveFocus();
    }

    // --- sizes ----------------------------------------------------------------

    readonly property real gap: Tokens.appearance.spacing.smaller
    readonly property int cardHeight: 60
    readonly property int maxCards: 3
    readonly property int shownCards: Math.min(root.cardKeys.length, root.maxCards)
    readonly property real cardsHeight: root.shownCards * root.cardHeight + Math.max(0, root.shownCards - 1) * cardList.spacing
    readonly property real cardsMaxHeight: root.maxCards * root.cardHeight + (root.maxCards - 1) * cardList.spacing
    readonly property real separatorHeight: root.gap + 1 + root.gap
    readonly property real cardsChrome: openHeader.implicitHeight + root.gap + root.separatorHeight
    readonly property real feedsHeight: tabs.implicitHeight + root.gap + optionsRow.implicitHeight + root.separatorHeight + hint.implicitHeight

    readonly property real wantedHeight: (root.cardKeys.length > 0 ? root.cardsChrome + root.cardsHeight : 0) + root.feedsHeight
    readonly property real maxHeight: root.cardsChrome + root.cardsMaxHeight + root.feedsHeight

    component Separator: Rectangle {
        Layout.fillWidth: true
        Layout.preferredHeight: 1
        Layout.topMargin: root.gap
        Layout.bottomMargin: root.gap
        color: Qt.alpha(Theme.on_surface_variant, 0.18)
    }

    component OptionLabel: StyledText {
        color: Theme.on_surface_variant
        font.pointSize: Tokens.appearance.fontSize.smaller
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 0

        // --- open slideshows ---

        StyledText {
            id: openHeader
            visible: root.cardKeys.length > 0
            Layout.fillWidth: true
            Layout.leftMargin: Tokens.appearance.padding.small
            Layout.bottomMargin: root.gap
            text: qsTr("Open")
            color: root.area === "cards" ? Theme.primary : Theme.on_surface_variant
            font.pointSize: Tokens.appearance.fontSize.smaller
            font.weight: Font.DemiBold
        }

        ListView {
            id: cardList
            visible: root.cardKeys.length > 0
            Layout.fillWidth: true
            Layout.preferredHeight: root.cardsHeight
            clip: true
            spacing: 4
            interactive: root.cardKeys.length > root.maxCards
            boundsBehavior: Flickable.StopAtBounds
            model: root.cardKeys
            currentIndex: root.cardIndex
            highlightFollowsCurrentItem: false

            highlight: Rectangle {
                width: cardList.width
                height: root.cardHeight
                y: cardList.currentItem?.y ?? 0
                radius: Tokens.appearance.rounding.small
                color: Qt.alpha(Theme.primary, 0.12)
                opacity: root.area === "cards" ? 1 : 0

                Behavior on y {
                    Anim {
                        type: Anim.FastSpatial
                    }
                }
                Behavior on opacity {
                    Anim {
                        type: Anim.StandardSmall
                    }
                }
            }

            onCurrentIndexChanged: cardList.positionViewAtIndex(cardList.currentIndex, ListView.Contain)

            delegate: SessionCard {
                id: sessionCard
                required property int index
                width: cardList.width
                height: root.cardHeight
                selected: root.area === "cards" && sessionCard.index === root.cardIndex
                onAction: name => Slideshow.control(sessionCard.modelData, name)
                onClicked: {
                    if (sessionCard.placeholder)
                        return;
                    root.area = "cards";
                    root.cardIndex = sessionCard.index;
                    root.forceActiveFocus();
                }
            }
        }

        Separator {
            visible: root.cardKeys.length > 0
        }

        // --- feeds and options ---

        TabStrip {
            id: tabs
            Layout.fillWidth: true
            Layout.preferredHeight: implicitHeight
            tabs: root.feedNames
            current: root.feedName
            animate: root.animate
            // Opening a feed twice is allowed; the dot makes it a choice, not
            // a surprise.
            dotFor: name => Slideshow.openCount(name) > 0 || Slideshow.starting.some(p => p.feed === name)
            // Dimmed while the keys drive the cards.
            opacity: root.area === "feeds" ? 1 : 0.55
            onPicked: name => {
                root.area = "feeds";
                root.feedName = name;
                root.forceActiveFocus();
            }

            Behavior on opacity {
                Anim {
                    type: Anim.StandardSmall
                }
            }

            StyledText {
                anchors.centerIn: parent
                visible: root.feedNames.length === 0
                text: Slideshow.error ? Slideshow.error : Slideshow.loading ? qsTr("Loading feeds…") : qsTr("No feeds in feeds.toml")
                color: Slideshow.error ? Theme.error : Theme.on_surface_variant
                font.pointSize: Tokens.appearance.fontSize.small
                elide: Text.ElideRight
                width: Math.min(implicitWidth, tabs.width)
            }
        }

        RowLayout {
            id: optionsRow
            Layout.fillWidth: true
            Layout.topMargin: root.gap
            Layout.leftMargin: Tokens.appearance.padding.normal
            spacing: Tokens.appearance.spacing.smaller
            enabled: root.selectedFeed !== null
            opacity: optionsRow.enabled ? 1 : 0.38

            OptionLabel {
                text: qsTr("mode")
            }
            ChipGroup {
                options: root.modes
                current: root.mode
                onPicked: value => root.pickedMode = value
            }

            Item {
                Layout.preferredWidth: Tokens.appearance.spacing.normal
            }

            OptionLabel {
                text: qsTr("every")
            }
            IconButton {
                icon: "remove"
                label: qsTr("Shorter interval")
                size: 28
                enabled: root.interval > root.intervalSteps[0]
                onClicked: root.stepInterval(-1)
            }
            StyledText {
                Layout.preferredWidth: 36
                horizontalAlignment: Text.AlignHCenter
                text: root.interval + "s"
                color: Theme.on_surface
                font.pointSize: Tokens.appearance.fontSize.small
                font.weight: Font.DemiBold
            }
            IconButton {
                icon: "add"
                label: qsTr("Longer interval")
                size: 28
                enabled: root.interval < root.intervalSteps[root.intervalSteps.length - 1]
                onClicked: root.stepInterval(1)
            }

            Item {
                Layout.preferredWidth: Tokens.appearance.spacing.normal
            }

            // Window keeps the slot's (or tile's) aspect; the image is cropped
            // to fill it instead of letterboxed.
            StyledRect {
                implicitWidth: cropRow.implicitWidth + 2 * Tokens.appearance.padding.large
                implicitHeight: 28
                radius: Tokens.appearance.rounding.full
                color: Qt.alpha(Theme.primary, root.crop ? 0.18 : 0)

                Row {
                    id: cropRow
                    anchors.centerIn: parent
                    spacing: 4

                    MaterialIcon {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "crop"
                        fill: root.crop ? 1 : 0
                        color: root.crop ? Theme.primary : Theme.on_surface_variant
                        font.pointSize: Tokens.appearance.fontSize.normal
                    }
                    StyledText {
                        anchors.verticalCenter: parent.verticalCenter
                        text: qsTr("crop")
                        color: root.crop ? Theme.primary : Theme.on_surface_variant
                        font.pointSize: Tokens.appearance.fontSize.small
                        font.weight: root.crop ? Font.DemiBold : Font.Normal
                    }
                }

                StateLayer {
                    radius: Tokens.appearance.rounding.full
                    effectColor: Theme.primary
                    onClicked: root.pickedCrop = root.crop ? 0 : 1
                }
            }

            Item {
                Layout.fillWidth: true
            }

            // For the mouse; ↵ does the same.
            StyledRect {
                implicitWidth: openRow.implicitWidth + 2 * Tokens.appearance.padding.larger
                implicitHeight: 32
                radius: Tokens.appearance.rounding.full
                color: Qt.alpha(Theme.primary, 0.18)

                Row {
                    id: openRow
                    anchors.centerIn: parent
                    spacing: 4

                    MaterialIcon {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "play_arrow"
                        fill: 1
                        color: Theme.primary
                        font.pointSize: Tokens.appearance.fontSize.normal
                    }
                    StyledText {
                        anchors.verticalCenter: parent.verticalCenter
                        text: qsTr("Open")
                        color: Theme.primary
                        font.pointSize: Tokens.appearance.fontSize.small
                        font.weight: Font.DemiBold
                    }
                }

                StateLayer {
                    radius: Tokens.appearance.rounding.full
                    effectColor: Theme.primary
                    onClicked: root.openSelected()
                }
            }
        }

        Separator {}

        StyledText {
            id: hint
            Layout.fillWidth: true
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.WordWrap
            text: {
                if (root.area === "cards")
                    return qsTr("n next  ·  b back  ·  p pause  ·  s keep  ·  x close  ·  ↓ feeds  ·  esc");
                const parts = [qsTr("↵ open"), qsTr("←→ feed"), qsTr("m mode"), qsTr("[ ] interval"), qsTr("c crop")];
                if (root.sessionCount > 0)
                    parts.push(qsTr("↑ open slideshows"));
                parts.push("esc");
                return parts.join("  ·  ");
            }
            color: Theme.on_surface_variant
            font.pointSize: Tokens.appearance.fontSize.smaller
            opacity: 0.8
        }
    }

    // --- keys -----------------------------------------------------------------

    focus: true

    Keys.onPressed: event => {
        const k = event.key;
        // Ctrl/Alt/Super chords are never ours (Esc bubbles to the panel).
        if (event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier))
            return;

        if (root.area === "cards") {
            switch (k) {
            case Qt.Key_Up:
            case Qt.Key_K:
                root.cardIndex = Math.max(0, root.cardIndex - 1);
                break;
            case Qt.Key_Down:
            case Qt.Key_J:
                if (root.cardIndex >= root.sessionCount - 1)
                    root.area = "feeds";
                else
                    root.cardIndex++;
                break;
            case Qt.Key_Tab:
            case Qt.Key_Backtab:
                root.area = "feeds";
                break;
            case Qt.Key_N:
                root.control("next");
                break;
            case Qt.Key_B:
            case Qt.Key_Backspace:
                root.control("back");
                break;
            case Qt.Key_P:
            case Qt.Key_Space:
                root.control("pause");
                break;
            case Qt.Key_S:
                root.control("keep");
                break;
            case Qt.Key_X:
            case Qt.Key_Delete:
                root.control("stop");
                break;
            case Qt.Key_Return:
            case Qt.Key_Enter:
                // Nothing to open from a card; swallowed rather than start the
                // (dimmed) selected feed by surprise.
                break;
            default:
                return;
            }
            event.accepted = true;
            return;
        }

        const shift = event.modifiers & Qt.ShiftModifier;
        switch (k) {
        case Qt.Key_Left:
        case Qt.Key_H:
        case Qt.Key_Backtab:
            root.cycleFeed(-1);
            break;
        case Qt.Key_Right:
        case Qt.Key_L:
        case Qt.Key_Tab:
            root.cycleFeed(1);
            break;
        case Qt.Key_Up:
        case Qt.Key_K:
            if (root.sessionCount === 0)
                return;
            root.area = "cards";
            root.cardIndex = root.sessionCount - 1;
            break;
        case Qt.Key_Return:
        case Qt.Key_Enter:
            root.openSelected();
            break;
        case Qt.Key_M:
            root.cycleMode(shift ? -1 : 1);
            break;
        case Qt.Key_C:
            root.pickedCrop = root.crop ? 0 : 1;
            break;
        case Qt.Key_BracketLeft:
            root.stepInterval(-1);
            break;
        case Qt.Key_BracketRight:
            root.stepInterval(1);
            break;
        default:
            return;
        }
        event.accepted = true;
    }
}
