pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts

import qs
import qs.components
import qs.style
import qs.style.motions
import qs.services

/**
 * Top to bottom: open slideshows (only when there are any), the feeds as cards
 * with a cover, a status line, a footer with how it opens (mode, interval,
 * crop) and Open, key hints. Windows open on the focused monitor (slideshow's
 * own default).
 *
 * Same model as the wallpaper picker: the panel holds the keyboard and every
 * key is an action. `area` says what the keys drive: the feeds ("feeds")
 * or the open slideshows above them ("cards").
 *
 * Feeds: ←→/hl or Tab/Shift+Tab switch feed, ↵ opens, m/M mode, [ ] interval,
 * c crop (fixed window aspect, image cropped to fill), v hides or shows the
 * feed's cover, ↑/k up to the open slideshows. Cards: the window's own keys (n next, b back,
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
    readonly property var modeIcons: ({
            floating: "picture_in_picture",
            pseudo: "fit_screen",
            tiled: "view_quilt"
        })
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
    readonly property int maxCards: 3
    readonly property int shownCards: Math.min(root.cardKeys.length, root.maxCards)
    readonly property real cardsHeight: root.shownCards * Tokens.size.card + Math.max(0, root.shownCards - 1) * cardList.spacing
    readonly property real cardsMaxHeight: root.maxCards * Tokens.size.card + (root.maxCards - 1) * cardList.spacing
    readonly property real cardsChrome: openHeader.implicitHeight + root.gap + Tokens.appearance.spacing.normal
    readonly property real feedsHeight: feedStrip.stripHeight + status.implicitHeight + Tokens.size.footer + hint.implicitHeight + 2 * root.gap + Tokens.appearance.spacing.small

    readonly property real wantedHeight: (root.cardKeys.length > 0 ? root.cardsChrome + root.cardsHeight : 0) + root.feedsHeight
    readonly property real maxHeight: root.cardsChrome + root.cardsMaxHeight + root.feedsHeight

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
            text: qsTr("Open now")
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
            Layout.bottomMargin: Tokens.appearance.spacing.normal
            spacing: Tokens.appearance.spacing.snug
            interactive: root.cardKeys.length > root.maxCards
            boundsBehavior: Flickable.StopAtBounds
            model: root.cardKeys
            currentIndex: root.cardIndex
            highlightFollowsCurrentItem: false

            highlight: SelectionMark {
                target: cardList.currentItem
                targetRadius: Tokens.appearance.rounding.normal
                opacity: root.area === "cards" ? 1 : 0

                Behavior on opacity {
                    Anim {
                        type: Anim.Fade
                    }
                }
            }

            onCurrentIndexChanged: cardList.positionViewAtIndex(cardList.currentIndex, ListView.Contain)

            delegate: SessionCard {
                id: sessionCard
                required property int index
                width: cardList.width
                height: Tokens.size.card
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

        // --- feeds ---

        // A Flickable + Row rather than a ListView, for the same reason as
        // TabStrip: a ListView forgets its place whenever the list changes.
        Flickable {
            id: feedStrip

            // Room for the selection ring inside the clip.
            readonly property int perView: 6
            // A few feeds fill the width; past `perView` they scroll, with the
            // next one peeking in.
            readonly property int shown: Math.max(4, Math.min(root.feedNames.length, feedStrip.perView))
            readonly property real cardWidth: Math.floor((feedStrip.width - 2 * Tokens.appearance.spacing.snug - (feedStrip.shown - 1) * Tokens.appearance.spacing.smaller) / (root.feedNames.length > feedStrip.perView ? feedStrip.perView + 0.4 : feedStrip.shown))
            readonly property real step: feedStrip.cardWidth + Tokens.appearance.spacing.smaller
            readonly property int index: root.feedNames.indexOf(root.feedName)
            readonly property int coverHeight: 176
            readonly property real stripHeight: feedStrip.coverHeight + 2 * Tokens.appearance.spacing.snug

            Layout.fillWidth: true
            Layout.preferredHeight: feedStrip.stripHeight
            contentWidth: feedRow.width + 2 * Tokens.appearance.spacing.snug
            contentHeight: height
            boundsBehavior: Flickable.StopAtBounds
            interactive: false
            clip: true
            // Dimmed while the keys drive the open slideshows.
            opacity: root.area === "feeds" ? 1 : Surfaces.dimOpacity

            Behavior on opacity {
                Anim {
                    type: Anim.Fade
                }
            }

            readonly property real maxX: Math.max(0, feedStrip.contentWidth - feedStrip.width)

            // The current card in view, with a bit of the next one.
            function reveal(animate: bool): void {
                if (feedStrip.index < 0)
                    return;
                const peek = feedStrip.cardWidth * 0.4;
                const left = feedStrip.index * feedStrip.step;
                const right = left + feedStrip.cardWidth + 2 * Tokens.appearance.spacing.snug;
                stripScroll.show(left - peek, right + peek, 0, feedStrip.maxX, animate && root.animate);
            }

            onIndexChanged: Qt.callLater(feedStrip.reveal, true)
            onMaxXChanged: Qt.callLater(feedStrip.reveal, false)

            ScrollAnim {
                id: stripScroll
                target: feedStrip
                property: "contentX"
            }

            Row {
                id: feedRow
                x: Tokens.appearance.spacing.snug
                y: Tokens.appearance.spacing.snug
                spacing: Tokens.appearance.spacing.smaller

                Repeater {
                    id: feedCards
                    model: root.feedNames

                    FeedCard {
                        id: feedCard
                        required property string modelData
                        feed: feedCard.modelData
                        width: feedStrip.cardWidth
                        height: feedStrip.coverHeight
                        selected: root.area === "feeds" && feedCard.feed === root.feedName
                        // First click picks it (to set how it opens), a click
                        // on the picked one opens it.
                        onClicked: {
                            const again = feedCard.selected;
                            root.area = "feeds";
                            root.feedName = feedCard.feed;
                            root.forceActiveFocus();
                            if (again)
                                root.openSelected();
                        }
                    }
                }
            }

            // In a layer of its own: a mark shares its target's coordinates.
            Item {
                x: Tokens.appearance.spacing.snug
                y: Tokens.appearance.spacing.snug

                SelectionMark {
                    target: feedStrip.index >= 0 && feedStrip.index < feedCards.count ? feedCards.itemAt(feedStrip.index) : null
                    outline: true
                    targetRadius: Tokens.appearance.rounding.small
                    animate: root.animate
                }
            }

            WheelHandler {
                target: null
                enabled: feedStrip.maxX > 0
                acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                onWheel: event => {
                    const pixel = event.pixelDelta.x || event.pixelDelta.y;
                    const delta = pixel !== 0 ? pixel : (event.angleDelta.x || event.angleDelta.y) / 2;
                    stripScroll.stop();
                    feedStrip.contentX = Math.max(0, Math.min(feedStrip.contentX - delta, feedStrip.maxX));
                    event.accepted = true;
                }
            }
        }

        StyledText {
            id: status
            Layout.fillWidth: true
            Layout.topMargin: root.gap
            Layout.leftMargin: Tokens.appearance.spacing.snug
            elide: Text.ElideRight
            color: Slideshow.error ? Theme.error : Theme.on_surface_variant
            font.pointSize: Tokens.appearance.fontSize.smaller
            text: {
                if (Slideshow.error)
                    return Slideshow.error;
                const f = root.selectedFeed;
                if (!f)
                    return Slideshow.loading ? qsTr("Loading feeds…") : qsTr("No feeds in feeds.toml");
                const parts = [f.name, f.sources === 1 ? qsTr("1 source") : qsTr("%1 sources").arg(f.sources)];
                const open = Slideshow.openCount(f.name);
                if (open > 0)
                    parts.push(qsTr("%1 open").arg(open));
                if (SlideshowCovers.isPrivate(f.name))
                    parts.push(qsTr("private, no cover is kept"));
                else if (SlideshowCovers.isHidden(f.name))
                    parts.push(qsTr("cover hidden"));
                return parts.join("  ·  ");
            }
        }

        // --- footer ---

        RowLayout {
            id: footer
            Layout.fillWidth: true
            Layout.fillHeight: false
            Layout.preferredHeight: Tokens.size.footer
            Layout.maximumHeight: Tokens.size.footer
            Layout.topMargin: root.gap
            spacing: Tokens.appearance.spacing.smaller
            enabled: root.selectedFeed !== null
            opacity: footer.enabled ? 1 : Surfaces.disabledOpacity

            ChipGroup {
                Layout.fillHeight: true
                filled: true
                options: root.modes.map(m => ({ label: m, icon: root.modeIcons[m] }))
                current: root.mode
                onPicked: value => root.pickedMode = value
            }

            Rectangle {
                Layout.fillHeight: true
                Layout.preferredWidth: intervalRow.implicitWidth + 2 * Tokens.appearance.padding.small
                radius: Tokens.appearance.rounding.full
                color: Surfaces.tonal

                Row {
                    id: intervalRow
                    anchors.centerIn: parent

                    IconButton {
                        anchors.verticalCenter: parent.verticalCenter
                        icon: "remove"
                        label: qsTr("Shorter interval")
                        enabled: root.interval > root.intervalSteps[0]
                        onClicked: root.stepInterval(-1)
                    }
                    StyledText {
                        anchors.verticalCenter: parent.verticalCenter
                        width: Tokens.size.footer
                        horizontalAlignment: Text.AlignHCenter
                        text: root.interval + "s"
                        font.weight: Font.DemiBold
                    }
                    IconButton {
                        anchors.verticalCenter: parent.verticalCenter
                        icon: "add"
                        label: qsTr("Longer interval")
                        enabled: root.interval < root.intervalSteps[root.intervalSteps.length - 1]
                        onClicked: root.stepInterval(1)
                    }
                }
            }

            // Window keeps the slot's (or tile's) aspect; the image is cropped
            // to fill it instead of letterboxed.
            IconButton {
                size: Tokens.size.footer
                tonal: true
                active: root.crop
                icon: "crop"
                label: qsTr("Crop to fill the window (c)")
                onClicked: root.pickedCrop = root.crop ? 0 : 1
            }

            Item {
                Layout.fillWidth: true
            }

            ActionButton {
                Layout.fillHeight: true
                icon: "play_arrow"
                text: qsTr("Open")
                onClicked: root.openSelected()
            }
        }

        KeyHints {
            id: hint
            Layout.fillWidth: true
            Layout.topMargin: Tokens.appearance.spacing.small
            hints: {
                if (root.area === "cards")
                    return [
                        { keys: ["b", "n"], label: qsTr("back / next") },
                        { keys: ["p"], label: qsTr("pause") },
                        { keys: ["s"], label: qsTr("keep") },
                        { keys: ["x"], label: qsTr("close") },
                        { keys: ["↓"], label: qsTr("feeds") }
                    ];
                const list = [
                    { keys: ["←", "→"], label: qsTr("feed") },
                    { keys: ["m"], label: qsTr("mode") },
                    { keys: ["[", "]"], label: qsTr("interval") },
                    { keys: ["c"], label: qsTr("crop") },
                    { keys: ["v"], label: qsTr("cover") }
                ];
                if (root.sessionCount > 0)
                    list.push({ keys: ["↑"], label: qsTr("open now") });
                list.push({ keys: ["↵"], label: qsTr("open") });
                return list;
            }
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
        case Qt.Key_V:
            SlideshowCovers.toggleHidden(root.feedName);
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
