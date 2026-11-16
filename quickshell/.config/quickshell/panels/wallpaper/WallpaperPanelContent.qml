pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import Quickshell
import Quickshell.Widgets

import qs
import qs.components
import qs.services
import qs.style
import qs.style.motions

/**
 * Folder tabs, a grid of the folder's images, and a footer with the palette
 * the selected image would theme the desktop with, the target monitor(s),
 * random and apply.
 *
 * No thumbnail cache: the grid only instantiates visible cells and each Image
 * decodes off-thread at cell size (JPEGs downscale while decoding), which is
 * fast enough for a library of ~100 images. Qt's pixmap cache keeps them for
 * the session.
 *
 * Palette: one chip per candidate seed matugen offers for the image, showing
 * the primary/secondary/tertiary that seed would produce. Picking a chip other
 * than the current one pins it (a set-theme override) when applying; picking
 * the automatic one again drops the pin. No live preview: nothing changes
 * until Apply.
 *
 * Feeds (slideshow's) are tabs after the folders. Their grid lists what was
 * already taken from the feed, oldest to newest, and grows at the end: moving
 * or scrolling into the last row fetches more for the target's orientation
 * (without applying anything), as does `f` or the footer, and switching to an
 * empty feed. Opening the panel never fetches by itself. A fetch shows up as
 * shimmering placeholders right away, each turning into its image as soon as
 * that image lands; the tab shows a progress bar (FetchBar) and the grid's
 * footer a got/asked count, so fetches running on other feeds stay visible.
 * Tabs that don't fit scroll sideways (wheel, or following the selection)
 * with faded edges. An automatic fetch that came back empty
 * backs off for a while; an explicit one always goes. Keep copies a feed image
 * into the library's rotation folder.
 *
 * Keys: arrows/hjkl move, Tab/Shift+Tab switch folder, [ ] pick the seed,
 * Enter applies, r random (a fresh one on a feed), f fetch, s keep, t cycles
 * the target, Esc closes.
 */
Item {
    id: root

    focus: true

    property string screenName: ""
    property bool open: false

    // --- targets -------------------------------------------------------------

    function orientationOf(screen: var): string {
        return screen.height > screen.width ? "portrait" : "landscape";
    }

    // [{ label, icon, monitors: [names] }]. Orientation entries only when the
    // setup actually mixes orientations; nothing to choose on a single screen.
    readonly property var targets: {
        const screens = Quickshell.screens;
        const list = [{ label: qsTr("This monitor"), icon: "monitor", monitors: [root.screenName] }];
        if (screens.length < 2)
            return list;
        const byOrientation = { landscape: [], portrait: [] };
        for (const s of screens)
            byOrientation[root.orientationOf(s)].push(s.name);
        if (byOrientation.landscape.length && byOrientation.portrait.length) {
            list.push({ label: qsTr("Landscape"), icon: "crop_landscape", monitors: byOrientation.landscape });
            list.push({ label: qsTr("Portrait"), icon: "crop_portrait", monitors: byOrientation.portrait });
        }
        list.push({ label: qsTr("All"), icon: "select_all", monitors: screens.map(s => s.name) });
        return list;
    }
    property int targetIndex: 0
    readonly property var target: root.targets[Math.min(root.targetIndex, root.targets.length - 1)]

    // Orientation of what we're picking for, or "" when the target mixes both.
    readonly property string targetOrientation: {
        const kinds = new Set(Quickshell.screens
            .filter(s => root.target.monitors.includes(s.name))
            .map(s => root.orientationOf(s)));
        return kinds.size === 1 ? [...kinds][0] : "";
    }

    // --- folders and images --------------------------------------------------

    // Library folders, then slideshow feeds (images already taken from them).
    // `key` tells them apart: a folder and a feed can share a name.
    readonly property var sources: Wallpapers.folders.map(f => Object.assign({ feed: false, key: "dir:" + f.name }, f))
        .concat(Wallpapers.feeds.map(f => Object.assign({ feed: true, key: "feed:" + f.name }, f)))

    // Tab keys, folders and feeds apart. Reassigned only when the set of tabs
    // changes, so the tab delegates aren't rebuilt for every image a fetch
    // brings in.
    property var folderTabs: []
    property var feedTabs: []

    function _syncTabs(): void {
        const folders = root.sources.filter(s => !s.feed).map(s => s.key);
        const feeds = root.sources.filter(s => s.feed).map(s => s.key);
        if (folders.join("\n") !== root.folderTabs.join("\n"))
            root.folderTabs = folders;
        if (feeds.join("\n") !== root.feedTabs.join("\n"))
            root.feedTabs = feeds;
    }

    onSourcesChanged: root._syncTabs()
    Component.onCompleted: root._syncTabs()

    // The tab is tracked by key, never by index: `sources` is rebuilt on every
    // listing and on every image a fetch brings in, and a feed appearing or
    // the daemon reordering them would otherwise move the selection.
    property string folderKey: ""
    readonly property int folderIndex: root.sources.findIndex(s => s.key === root.folderKey)
    readonly property var folder: root.folderIndex >= 0 ? root.sources[root.folderIndex] : null
    readonly property bool isFeed: root.folder?.feed ?? false

    // Images still on their way for this feed: one placeholder each, after
    // the real ones. Each arrival takes the first placeholder's place.
    readonly property int pending: root.isFeed ? Wallpapers.fetchPending(root.folder.name) : 0
    readonly property bool fetchingHere: root.isFeed && Wallpapers.isFetching(root.folder.name)
    readonly property int realCount: root.folder?.images.length ?? 0
    readonly property var images: {
        const real = root.folder?.images ?? [];
        const skeletons = [];
        for (let i = 0; i < root.pending; i++)
            skeletons.push({ skeleton: i });
        return real.concat(skeletons);
    }

    readonly property var current: root.images[grid.currentIndex] ?? null
    readonly property var selected: root.current && root.current.skeleton === undefined ? root.current : null
    readonly property string selectedPath: root.selected?.path ?? ""

    // --- palette -------------------------------------------------------------

    // undefined while set-theme is still answering, null if it failed.
    readonly property var palette: Wallpapers.palettes[root.selectedPath]
    // The chip picked here, or -1 for "whatever set-theme picks now".
    property int seedChoice: -1
    readonly property int shownSeed: root.seedChoice >= 0 ? root.seedChoice : (root.palette?.chosen ?? -1)
    // Applying passes a seed only when it differs from what set-theme would do.
    readonly property bool seedChanged: !!root.palette && root.seedChoice >= 0 && root.seedChoice !== root.palette.chosen

    // Ask for the palette after the selection settles: arrowing through the
    // grid shouldn't queue a matugen run per image passed.
    onSelectedPathChanged: {
        root.seedChoice = -1;
        paletteDelay.restart();
    }

    Timer {
        id: paletteDelay
        interval: 180
        onTriggered: Wallpapers.requestPalette(root.selectedPath)
    }

    Connections {
        target: Wallpapers

        // A pin dropped the cached entry: fetch it again if it's on display.
        function onPalettesChanged() {
            if (root.open && Wallpapers.palettes[root.selectedPath] === undefined)
                paletteDelay.restart();
        }
    }

    function cycleSeed(step: int): void {
        const n = root.palette?.candidates.length ?? 0;
        if (n > 0)
            root.seedChoice = (Math.max(root.shownSeed, 0) + step + n) % n;
    }

    function baseName(path: string): string {
        return path.substring(path.lastIndexOf("/") + 1);
    }

    function fileUrl(path: string): string {
        return "file://" + path.split("/").map(encodeURIComponent).join("/");
    }

    function cycleFolder(step: int): void {
        const n = root.sources.length;
        if (n === 0)
            return;
        const from = root.folderIndex >= 0 ? root.folderIndex : (step > 0 ? -1 : 0);
        root.folderKey = root.sources[(from + step + n) % n].key;
    }

    function applySelected(): void {
        if (!root.selected)
            return;
        const seed = !root.seedChanged ? -1 : root.seedChoice === root.palette.auto ? "auto" : root.seedChoice;
        Wallpapers.apply(root.selected.path, root.target.monitors, seed);
        root.seedChoice = -1;
    }

    // On a feed tab: a fresh image straight from the feed, applied.
    function randomize(): void {
        if (!root.folder)
            return;
        if (root.isFeed)
            Wallpapers.applyFromFeed(root.folder.name, root.target.monitors);
        else
            Wallpapers.random(root.folder.name, root.target.monitors);
    }

    // Orientations to fetch for: the target's, or both when it mixes them.
    readonly property var fetchRatios: root.targetOrientation ? [root.targetOrientation] : ["landscape", "portrait"]

    // About two rows' worth, split between the orientations asked for.
    function fetchMore(): void {
        if (!root.isFeed || root.fetchingHere)
            return;
        const total = Math.max(4, grid.columns * 2);
        Wallpapers.fetch(root.folder.name, root.fetchRatios, Math.ceil(total / root.fetchRatios.length));
    }

    // How long an automatic fetch waits after one that brought nothing.
    readonly property int autoFetchBackoffMs: 20000

    // Whether this feed is in that wait, for the footer. Date.now() isn't
    // reactive, so a clock ticks while there is a wait to end.
    property double _now: Date.now()
    readonly property double _failedAt: root.isFeed ? Wallpapers.fetchFailedAt[root.folder.name] ?? 0 : 0
    readonly property bool backingOff: root._now - root._failedAt < root.autoFetchBackoffMs

    on_FailedAtChanged: root._now = Date.now()

    Timer {
        interval: 1000
        repeat: true
        running: root.open && root.backingOff
        onTriggered: root._now = Date.now()
    }

    // The automatic trigger (reaching the end, an empty feed): same as `f`,
    // but it backs off after a fetch that came back empty, so scrolling around
    // the end of a dry feed doesn't hammer the daemon.
    function autoFetch(): void {
        if (!root.open || !root.isFeed || root.fetchingHere)
            return;
        const failedAt = Wallpapers.fetchFailedAt[root.folder.name] ?? 0;
        if (Date.now() - failedAt < root.autoFetchBackoffMs)
            return;
        root.fetchMore();
    }

    function inLastRow(index: int): bool {
        return index >= 0 && grid.columns > 0 && root.realCount > 0
            && Math.floor(index / grid.columns) === Math.floor((root.realCount - 1) / grid.columns);
    }

    // After a key move: placeholders aren't selectable (the selection waits on
    // the last image and jumps to the first new one when it lands), and the
    // last row asks for more.
    property bool _followArrival: false

    function afterMove(): void {
        if (root.realCount > 0 && grid.currentIndex >= root.realCount) {
            grid.currentIndex = root.realCount - 1;
            root._followArrival = true;
        }
        if (root.isFeed && root.inLastRow(grid.currentIndex))
            root.autoFetch();
    }

    function keepSelected(): void {
        if (root.selected && Wallpapers.isFeedImage(root.selected.path))
            Wallpapers.keep(root.selected.path);
    }

    // Opening lands on the folder and image currently on this monitor.
    function selectCurrent(): void {
        const current = Wallpapers.monitors[root.screenName] ?? "";
        const source = root.sources.find(s => s.images.some(img => img.path === current));
        if (!source) {
            if (root.folderIndex < 0 && root.sources.length)
                root.folderKey = root.sources[0].key;
            grid.currentIndex = 0;
            return;
        }
        root.folderKey = source.key;
        root.syncImages();
        const i = root.images.findIndex(img => img.path === current);
        grid.currentIndex = i;
        // Jump, don't animate: the panel is sliding in anyway.
        scrollAnim.stop();
        grid.positionViewAtIndex(i, GridView.Center);
    }

    // Lands on `key` if the listing has it, else on the current wallpaper.
    function selectOnOpen(key: string): void {
        root._opening = true;
        if (key && root.sources.some(s => s.key === key))
            root.folderKey = key;
        else
            root.selectCurrent();
        root._opening = false;
    }

    // Set when the panel opens before the first listing arrived: what to
    // select once it does ("" = the current wallpaper's folder).
    property bool _selectOnLoad: false
    property string _wantedKey: ""

    onOpenChanged: {
        if (!root.open)
            return;
        // targetIndex is kept on purpose: the target chosen last time stays.
        root.seedChoice = -1;
        root.forceActiveFocus();
        // A feed asked for by `wallpaper openFeed` (or a bind) wins over the
        // current wallpaper's folder.
        const wanted = ShellState.menus.wallpaperFeed;
        ShellState.menus.wallpaperFeed = "";
        const key = wanted ? "feed:" + wanted : "";
        // Cheap (~0.5s, headers only), so always re-read: new files show up.
        // Keep showing the previous listing meanwhile; the very first open has
        // none, so it selects once the listing arrives.
        if (root.sources.length) {
            root.selectOnOpen(key);
        } else {
            root._selectOnLoad = true;
            root._wantedKey = key;
        }
        Wallpapers.refreshLibraryIfStale(true);
    }

    Connections {
        target: Wallpapers

        function onLibraryUpdated() {
            if (root._selectOnLoad) {
                root._selectOnLoad = false;
                root.selectOnOpen(root._wantedKey);
                root._wantedKey = "";
                return;
            }
            // The tab follows its key and the grid model is diffed in place
            // (syncImages), so selection and scroll survive a refresh by
            // themselves. Only a tab that went away needs somewhere to land.
            if (root.folderIndex < 0 && root.sources.length)
                root.folderKey = root.sources[0].key;
        }
    }

    onFolderKeyChanged: {
        root.syncImages();
        // Feed lists read oldest→newest, so a feed opens on its newest image.
        root._followArrival = false;
        grid.currentIndex = root.isFeed ? root.realCount - 1 : 0;
        // Switching to an empty feed is asking for its images. Only a switch
        // made here, though: opening the panel never fetches on its own.
        if (root.isFeed && root.realCount === 0 && !root._opening) {
            root._followArrival = true;
            root.autoFetch();
        }
    }

    // Set while onOpenChanged picks the tab, so landing on a feed isn't
    // taken as switching to it.
    property bool _opening: false

    // --- grid model ----------------------------------------------------------

    // The grid's model mirrors root.images, but is updated with a diff instead
    // of being replaced: a refresh after a fetch only inserts the new cells, so
    // the existing ones (and their decoded images, scroll and selection) stay
    // put. Replacing a JS array model recreated every cell, which made the grid
    // flash and jump.
    ListModel {
        id: imageModel
    }

    property string _syncedKey: "\u0000"
    property bool _refilling: false

    Timer {
        id: refillDone
        interval: 100
        onTriggered: root._refilling = false
    }

    onImagesChanged: root.syncImages()

    // Placeholders are keyed by position: when an image lands the last key
    // goes and the image is inserted before the rest, so they slide along
    // and the image takes the first one's place.
    function _key(img: var): string {
        return img.skeleton !== undefined ? "\u0000sk" + img.skeleton : img.path;
    }

    function _rowKey(row: var): string {
        return row.isSkeleton ? "\u0000sk" + row.skeletonIndex : row.imgPath;
    }

    function _row(img: var): var {
        const sk = img.skeleton !== undefined;
        return {
            imgPath: sk ? "" : img.path,
            imgW: img.width ?? 0,
            imgH: img.height ?? 0,
            isSkeleton: sk,
            skeletonIndex: sk ? img.skeleton : -1
        };
    }

    // Idempotent: calling it again with nothing new does nothing.
    function syncImages(): void {
        const items = root.images;
        const key = root.folder?.key ?? "";
        if (key !== root._syncedKey) {
            root._syncedKey = key;
            root._refilling = true;
            imageModel.clear();
            for (const img of items)
                imageModel.append(root._row(img));
            // The view lays out (and picks transitions) after this returns.
            refillDone.restart();
            return;
        }

        let realBefore = 0;
        for (let i = 0; i < imageModel.count; i++) {
            if (!imageModel.get(i).isSkeleton)
                realBefore++;
        }

        const wanted = items.map(root._key);
        const keep = new Set(wanted);
        for (let i = imageModel.count - 1; i >= 0; i--) {
            if (!keep.has(root._rowKey(imageModel.get(i))))
                imageModel.remove(i);
        }
        for (let i = 0; i < wanted.length; i++) {
            if (i < imageModel.count && root._rowKey(imageModel.get(i)) === wanted[i])
                continue;
            let from = -1;
            for (let j = i + 1; j < imageModel.count; j++) {
                if (root._rowKey(imageModel.get(j)) === wanted[i]) {
                    from = j;
                    break;
                }
            }
            if (from >= 0)
                imageModel.move(from, i, 1);
            else
                imageModel.insert(i, root._row(items[i]));
        }

        // Asked for more by moving past the end (or into an empty feed): the
        // selection goes to the first image that lands.
        if (root._followArrival && root.realCount > realBefore) {
            root._followArrival = false;
            grid.currentIndex = realBefore;
        } else if (grid.currentIndex >= root.realCount && root.realCount > 0) {
            // The placeholder it was on went away with nothing in its place.
            grid.currentIndex = root.realCount - 1;
        }
        if (!root.fetchingHere)
            root._followArrival = false;
    }

    Keys.onPressed: event => {
        switch (event.key) {
        case Qt.Key_Left:
        case Qt.Key_H:
            grid.moveCurrentIndexLeft();
            root.afterMove();
            break;
        case Qt.Key_Right:
        case Qt.Key_L:
            grid.moveCurrentIndexRight();
            root.afterMove();
            break;
        case Qt.Key_Up:
        case Qt.Key_K:
            grid.moveCurrentIndexUp();
            root.afterMove();
            break;
        case Qt.Key_Down:
        case Qt.Key_J:
            grid.moveCurrentIndexDown();
            root.afterMove();
            break;
        case Qt.Key_Tab:
            root.cycleFolder(1);
            break;
        case Qt.Key_Backtab:
            root.cycleFolder(-1);
            break;
        case Qt.Key_BracketLeft:
            root.cycleSeed(-1);
            break;
        case Qt.Key_BracketRight:
            root.cycleSeed(1);
            break;
        case Qt.Key_Return:
        case Qt.Key_Enter:
            root.applySelected();
            break;
        case Qt.Key_R:
            root.randomize();
            break;
        case Qt.Key_T:
            root.targetIndex = (root.targetIndex + 1) % root.targets.length;
            break;
        case Qt.Key_F:
            // On the newest image (or none): follow to the first new one.
            root._followArrival = grid.currentIndex >= root.realCount - 1;
            root.fetchMore();
            break;
        case Qt.Key_S:
            root.keepSelected();
            break;
        case Qt.Key_Escape:
            ShellState.menus.wallpaper = false;
            break;
        default:
            return;
        }
        event.accepted = true;
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: Tokens.appearance.spacing.small

        // --- folder tabs ---------------------------------------------------
        // A plain Flickable + Row instead of a ListView: a ListView resets its
        // currentIndex and scroll whenever its model array is replaced, which
        // happened on every listing and every image a fetch brought in, and
        // left the pill on one tab and the highlighted label on another. Here
        // both read root.folderKey, and the delegates only rebuild when the set
        // of tabs changes (folderTabs/feedTabs).
        Item {
            id: tabStrip
            Layout.fillWidth: true
            Layout.preferredHeight: 36
            Layout.maximumHeight: 36

            readonly property bool overflowing: tabRow.width > tabFlick.width + 1
            // How far the edges fade when there's more to scroll to.
            readonly property real fadeWidth: 36

            // The selected tab's item, found by key: no index can go stale.
            readonly property Item currentTab: {
                const key = root.folderKey;
                const kids = tabRow.children;
                for (let i = 0; i < kids.length; i++) {
                    if (kids[i].tabKey === key)
                        return kids[i];
                }
                return null;
            }

            // Brings the selected tab into view, clear of the faded edges.
            function reveal(animate: bool): void {
                const t = tabStrip.currentTab;
                if (!t)
                    return;
                const max = Math.max(0, tabRow.width - tabFlick.width);
                const from = tabScroll.running ? tabScroll.to : tabFlick.contentX;
                let x = from;
                if (t.x - tabStrip.fadeWidth < x)
                    x = t.x - tabStrip.fadeWidth;
                else if (t.x + t.width + tabStrip.fadeWidth > x + tabFlick.width)
                    x = t.x + t.width + tabStrip.fadeWidth - tabFlick.width;
                x = Math.max(0, Math.min(x, max));
                if (x === from)
                    return;
                tabScroll.stop();
                if (animate && root.open) {
                    tabScroll.to = x;
                    tabScroll.start();
                } else {
                    tabFlick.contentX = x;
                }
            }

            onCurrentTabChanged: Qt.callLater(tabStrip.reveal, true)
            onWidthChanged: Qt.callLater(tabStrip.reveal, false)

            Flickable {
                id: tabFlick
                anchors.fill: parent
                contentWidth: tabRow.width
                contentHeight: height
                flickableDirection: Flickable.HorizontalFlick
                boundsBehavior: Flickable.StopAtBounds
                // Wheel and keys scroll it (WheelHandler below, reveal());
                // dragging would only fight the tabs' clicks.
                interactive: false
                clip: true

                onContentWidthChanged: Qt.callLater(tabStrip.reveal, false)

                // Fade whichever edge has tabs hidden past it.
                layer.enabled: tabStrip.overflowing
                layer.effect: MultiEffect {
                    maskEnabled: true
                    maskSource: tabFade
                }

                Anim {
                    id: tabScroll
                    target: tabFlick
                    property: "contentX"
                    type: Anim.Standard
                }

                // Slides between tabs. Positioned from the same key the labels
                // read, so the two can't disagree.
                Rectangle {
                    id: pill
                    readonly property Item tab: tabStrip.currentTab
                    // No slide in from wherever it last was when it (re)appears.
                    property bool animate: false

                    visible: pill.tab !== null
                    x: pill.tab?.x ?? 0
                    width: pill.tab?.width ?? 0
                    height: tabStrip.height
                    radius: Tokens.appearance.rounding.full
                    color: Qt.alpha(Theme.primary, 0.18)

                    onTabChanged: {
                        if (!pill.tab)
                            pill.animate = false;
                        else if (!pill.animate)
                            Qt.callLater(() => pill.animate = pill.tab !== null);
                    }

                    Behavior on x {
                        enabled: pill.animate
                        Anim { type: Anim.FastSpatial }
                    }
                    Behavior on width {
                        enabled: pill.animate
                        Anim { type: Anim.FastSpatial }
                    }
                }

                Row {
                    id: tabRow
                    height: tabStrip.height
                    spacing: Tokens.appearance.spacing.smaller

                    Repeater {
                        model: root.folderTabs
                        delegate: tabDelegate
                    }

                    // Library folders on one side, feeds on the other.
                    Rectangle {
                        visible: root.folderTabs.length > 0 && root.feedTabs.length > 0
                        anchors.verticalCenter: parent.verticalCenter
                        width: 1
                        height: 16
                        color: Qt.alpha(Theme.on_surface_variant, 0.3)
                    }

                    Repeater {
                        model: root.feedTabs
                        delegate: tabDelegate
                    }
                }
            }

            Rectangle {
                id: tabFade
                anchors.fill: tabFlick
                visible: false
                layer.enabled: true

                readonly property real edge: Math.min(tabStrip.fadeWidth, width / 4) / Math.max(width, 1)

                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop {
                        position: 0
                        color: tabFlick.contentX <= 0.5 ? "black" : "transparent"
                    }
                    GradientStop { position: tabFade.edge; color: "black" }
                    GradientStop { position: 1 - tabFade.edge; color: "black" }
                    GradientStop {
                        position: 1
                        color: tabFlick.contentX >= tabRow.width - tabFlick.width - 0.5 ? "black" : "transparent"
                    }
                }
            }

            // Vertical wheels scroll the strip sideways too.
            WheelHandler {
                target: null
                enabled: tabStrip.overflowing
                acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                onWheel: event => {
                    const pixel = event.pixelDelta.x || event.pixelDelta.y;
                    const delta = pixel !== 0 ? pixel : (event.angleDelta.x || event.angleDelta.y) / 2;
                    const max = Math.max(0, tabRow.width - tabFlick.width);
                    tabScroll.stop();
                    tabFlick.contentX = Math.max(0, Math.min(tabFlick.contentX - delta, max));
                    event.accepted = true;
                }
            }

            Component {
                id: tabDelegate

                Item {
                    id: tab
                    required property string modelData
                    readonly property string tabKey: tab.modelData
                    readonly property bool feed: tab.tabKey.startsWith("feed:")
                    readonly property string name: tab.tabKey.slice(tab.tabKey.indexOf(":") + 1)
                    readonly property bool current: tab.tabKey === root.folderKey
                    readonly property bool fetching: tab.feed && Wallpapers.isFetching(tab.name)
                    readonly property var progress: tab.feed ? Wallpapers.fetchProgress[tab.name] ?? null : null

                    // Sized for the bold label, so selecting a tab doesn't
                    // nudge the ones after it.
                    width: tabLabel.width + 2 * Tokens.appearance.padding.larger
                    height: tabStrip.height

                    TextMetrics {
                        id: boldName
                        text: tab.name
                        font.family: nameText.font.family
                        font.pointSize: nameText.font.pointSize
                        font.weight: Font.DemiBold
                    }

                    Row {
                        id: tabLabel
                        anchors.centerIn: parent
                        width: (tabIcon.visible ? tabIcon.implicitWidth + spacing : 0) + Math.ceil(boldName.advanceWidth)
                        spacing: 4

                        MaterialIcon {
                            id: tabIcon
                            anchors.verticalCenter: parent.verticalCenter
                            visible: tab.feed
                            text: tab.fetching ? "cloud_download" : "cloud"
                            fill: tab.fetching ? 1 : 0
                            color: tab.current || tab.fetching ? Theme.primary : Theme.on_surface_variant
                            font.pointSize: Tokens.appearance.fontSize.small
                        }
                        StyledText {
                            id: nameText
                            anchors.verticalCenter: parent.verticalCenter
                            width: Math.ceil(boldName.advanceWidth)
                            horizontalAlignment: Text.AlignHCenter
                            text: tab.name
                            color: tab.current ? Theme.primary : Theme.on_surface_variant
                            font.pointSize: Tokens.appearance.fontSize.small
                            font.weight: tab.current ? Font.DemiBold : Font.Normal
                        }
                    }

                    // A fetch on this feed, visible from any tab: what landed
                    // so far, with a sweep while it waits on the rest.
                    FetchBar {
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: 4
                        width: tabLabel.width
                        height: 3
                        running: tab.fetching
                        progress: tab.progress && tab.progress.asked > 0 ? tab.progress.got / tab.progress.asked : 0
                        opacity: tab.fetching ? 1 : 0
                        visible: opacity > 0

                        Behavior on opacity {
                            Anim { type: Anim.StandardSmall }
                        }
                    }

                    StateLayer {
                        radius: Tokens.appearance.rounding.full
                        effectColor: Theme.primary
                        acceptsWheel: false
                        onClicked: {
                            root.folderKey = tab.tabKey;
                            root.forceActiveFocus();
                        }
                    }
                }
            }
        }

        // --- image grid ----------------------------------------------------
        GridView {
            id: grid
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            model: imageModel
            cacheBuffer: 0

            // Room for the selection ring (offset + scale) inside the clip, so
            // it isn't cut by the grid's edges.
            readonly property int edge: 8
            leftMargin: edge
            rightMargin: edge
            topMargin: edge
            bottomMargin: edge
            boundsBehavior: Flickable.StopAtBounds

            readonly property bool portraitCells: root.targetOrientation === "portrait"
            readonly property int columns: Math.max(2, Math.round((grid.width - 2 * grid.edge) / (grid.portraitCells ? 170 : 300)))
            cellWidth: Math.floor((grid.width - 2 * grid.edge) / grid.columns)
            cellHeight: Math.floor(grid.cellWidth * (grid.portraitCells ? 16 / 9 : 9 / 16))

            // The highlight is positioned by hand (to slide with Anim), which
            // also turns off GridView's own keep-current-in-view, so scroll
            // here: just enough to bring the selected row fully into view.
            onCurrentIndexChanged: grid.ensureVisible(grid.currentIndex)

            function ensureVisible(index: int): void {
                if (index < 0 || grid.columns <= 0)
                    return;
                const top = Math.floor(index / grid.columns) * grid.cellHeight + grid.originY - grid.edge;
                const bottom = top + grid.cellHeight + 2 * grid.edge;
                const viewTop = scrollAnim.running ? scrollAnim.to : grid.contentY;
                let y = viewTop;
                if (top < viewTop)
                    y = top;
                else if (bottom > viewTop + grid.height)
                    y = bottom - grid.height;
                y = Math.max(grid.originY - grid.topMargin,
                    Math.min(y, grid.originY + grid.contentHeight + grid.bottomMargin - grid.height));
                if (y === viewTop)
                    return;
                scrollAnim.to = y;
                scrollAnim.restart();
            }

            Anim {
                id: scrollAnim
                target: grid
                property: "contentY"
                type: Anim.Standard
            }

            // A wheel or drag takes over from a running keyboard scroll.
            onMovementStarted: scrollAnim.stop()

            // Scrolling (wheel or drag) to the bottom of a feed asks for more.
            // Only a user's movement: a refresh or a keyboard scroll landing at
            // the end doesn't (keys have their own trigger, in afterMove).
            onAtYEndChanged: if (grid.atYEnd && grid.moving) root.autoFetch()

            // One phase for every placeholder, offset by its position, so the
            // shimmer reads as a single sweep across the grid.
            property real shimmer: 0
            NumberAnimation on shimmer {
                running: root.pending > 0 && root.open
                from: 0
                to: 1
                duration: 1400
                loops: Animation.Infinite
            }

            // New images pop in; the placeholders after them slide over.
            add: Transition {
                // Not for a tab's whole grid being filled in at once.
                enabled: !root._refilling
                Anim { property: "opacity"; from: 0; to: 1; type: Anim.Standard }
                Anim { property: "scale"; from: 0.85; to: 1; type: Anim.FastSpatial }
            }
            remove: Transition {
                Anim { property: "opacity"; to: 0; type: Anim.StandardSmall }
                Anim { property: "scale"; to: 0.85; type: Anim.StandardSmall }
            }
            displaced: Transition {
                Anim { properties: "x,y"; type: Anim.FastSpatial }
                // A displaced cell caught mid-add would stay half faded.
                Anim { property: "opacity"; to: 1; type: Anim.StandardSmall }
                Anim { property: "scale"; to: 1; type: Anim.StandardSmall }
            }

            highlightFollowsCurrentItem: false
            property real ringX: 0
            property real ringY: 0
            onCurrentItemChanged: {
                if (currentItem) {
                    ringX = currentItem.x;
                    ringY = currentItem.y;
                }
            }

            highlight: Rectangle {
                // Over the cells, sliding with the selection. Keeps its place
                // while the model is swapped (currentItem null for a frame).
                z: 2
                x: (grid.currentItem ? grid.currentItem.x : grid.ringX) + grid.cellPadding - 3
                y: (grid.currentItem ? grid.currentItem.y : grid.ringY) + grid.cellPadding - 3
                width: grid.cellWidth - 2 * grid.cellPadding + 6
                height: grid.cellHeight - 2 * grid.cellPadding + 6
                visible: root.selected !== null
                radius: Tokens.appearance.rounding.small + 3
                // Grows with the selected cell so the ring stays concentric
                // with it (same 3px gap, radius = cell radius + gap).
                scale: grid.selectedScale
                color: "transparent"
                border.width: 2
                border.color: Theme.primary

                Behavior on x {
                    Anim { type: Anim.FastSpatial }
                }
                Behavior on y {
                    Anim { type: Anim.FastSpatial }
                }
            }

            readonly property int cellPadding: 6
            readonly property real selectedScale: 1.03

            delegate: Item {
                id: cell
                required property string imgPath
                required property int imgW
                required property int imgH
                required property bool isSkeleton
                required property int index
                readonly property var modelData: ({ path: cell.imgPath, width: cell.imgW, height: cell.imgH })

                readonly property bool isSelected: GridView.isCurrentItem
                readonly property var showingOn: cell.isSkeleton ? [] : Wallpapers.monitorsShowing(cell.modelData.path)
                readonly property bool otherOrientation: !cell.isSkeleton && root.targetOrientation !== ""
                    && (Wallpapers.isPortrait(cell.modelData) ? "portrait" : "landscape") !== root.targetOrientation

                width: grid.cellWidth
                height: grid.cellHeight

                // An image on its way from the feed: a soft shimmer that sweeps
                // across all of them (grid.shimmer), offset by where it sits.
                ClippingRectangle {
                    id: skeleton
                    visible: cell.isSkeleton
                    anchors.fill: parent
                    anchors.margins: grid.cellPadding
                    radius: Tokens.appearance.rounding.small
                    color: Qt.alpha(Theme.primary, 0.08)

                    Rectangle {
                        readonly property real sweep: grid.width + 2 * width
                        width: Math.max(skeleton.width * 0.6, 80)
                        height: skeleton.height * 2
                        y: -skeleton.height / 2
                        // Slightly diagonal, travelling left to right.
                        rotation: 20
                        x: grid.shimmer * sweep - width - cell.x + cell.y * 0.25
                        gradient: Gradient {
                            orientation: Gradient.Horizontal
                            GradientStop { position: 0; color: "transparent" }
                            GradientStop { position: 0.5; color: Qt.alpha(Theme.primary, 0.14) }
                            GradientStop { position: 1; color: "transparent" }
                        }
                    }

                    MaterialIcon {
                        anchors.centerIn: parent
                        text: "image"
                        color: Qt.alpha(Theme.primary, 0.35)
                        font.pointSize: Tokens.appearance.fontSize.extraLarge * 0.7
                    }
                }

                // ClippingRectangle, not clip: true: plain clipping is
                // rectangular, so the image would poke out of the rounded
                // corners the selection ring follows.
                ClippingRectangle {
                    id: frame
                    visible: !cell.isSkeleton
                    anchors.fill: parent
                    anchors.margins: grid.cellPadding
                    radius: Tokens.appearance.rounding.small
                    color: Qt.alpha(Theme.primary, 0.12)
                    scale: cell.isSelected ? grid.selectedScale : 1
                    // Still selectable, just quieter: it would be cropped hard.
                    opacity: cell.otherOrientation ? 0.45 : 1

                    Behavior on scale {
                        Anim { type: Anim.FastSpatial }
                    }
                    Behavior on opacity {
                        Anim { type: Anim.StandardSmall }
                    }

                    Image {
                        id: img
                        anchors.fill: parent
                        source: cell.isSkeleton ? "" : root.fileUrl(cell.modelData.path)
                        // One decode size for every cell shape: switching the
                        // target between landscape and portrait reuses the
                        // pixmap cache instead of re-decoding the folder.
                        sourceSize.height: 400
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                        cache: true
                        smooth: true
                        opacity: img.status === Image.Ready ? 1 : 0

                        Behavior on opacity {
                            Anim { type: Anim.Standard }
                        }
                    }

                    // Placeholder while decoding.
                    Rectangle {
                        anchors.fill: parent
                        color: Qt.alpha(Theme.primary, 0.10)
                        visible: img.status !== Image.Ready

                        SequentialAnimation on opacity {
                            running: img.status === Image.Loading
                            loops: Animation.Infinite
                            Anim { from: 1; to: 0.4; type: Anim.StandardLarge }
                            Anim { from: 0.4; to: 1; type: Anim.StandardLarge }
                        }

                        MaterialIcon {
                            anchors.centerIn: parent
                            visible: img.status === Image.Error
                            text: "broken_image"
                            color: Theme.on_surface_variant
                        }
                    }

                    // Where it's on screen now; names only when it's not everywhere.
                    Rectangle {
                        visible: cell.showingOn.length > 0
                        anchors.top: parent.top
                        anchors.right: parent.right
                        anchors.margins: Tokens.appearance.padding.small
                        height: 22
                        width: badgeRow.implicitWidth + 2 * Tokens.appearance.padding.small
                        radius: Tokens.appearance.rounding.full
                        color: Theme.primary

                        Row {
                            id: badgeRow
                            anchors.centerIn: parent
                            spacing: 3

                            MaterialIcon {
                                anchors.verticalCenter: parent.verticalCenter
                                text: "check"
                                fill: 1
                                color: Theme.on_primary
                                font.pointSize: Tokens.appearance.fontSize.small
                            }
                            StyledText {
                                anchors.verticalCenter: parent.verticalCenter
                                visible: cell.showingOn.length < Quickshell.screens.length
                                text: cell.showingOn.join(" · ")
                                color: Theme.on_primary
                                font.pointSize: Tokens.appearance.fontSize.smaller
                                font.weight: Font.DemiBold
                            }
                        }
                    }

                    StateLayer {
                        radius: Tokens.appearance.rounding.small
                        effectColor: Theme.on_surface
                        acceptsWheel: false
                        onClicked: {
                            grid.currentIndex = cell.index;
                            root.applySelected();
                            root.forceActiveFocus();
                        }
                    }
                }
            }

            StyledText {
                anchors.centerIn: parent
                visible: grid.count === 0
                text: Wallpapers.libraryLoading && !root.sources.length ? qsTr("Loading wallpapers…")
                    : root.isFeed ? qsTr("Nothing from this feed yet · f to fetch")
                    : qsTr("No images here")
                color: Theme.on_surface_variant
                font.pointSize: Tokens.appearance.fontSize.normal
            }

            // A feed's grid ends in a quiet status line instead of a tile:
            // what the next fetch will do, or how the current one is going.
            // Clicking it fetches, like `f`.
            footer: Item {
                id: gridFooter
                width: grid.width - grid.leftMargin - grid.rightMargin
                height: root.isFeed && root.realCount > 0 ? 44 : 0
                visible: height > 0

                readonly property var progress: root.isFeed ? Wallpapers.fetchProgress[root.folder.name] ?? null : null
                readonly property bool backingOff: root.isFeed && !root.fetchingHere && root.backingOff

                Rectangle {
                    id: footerPill
                    anchors.centerIn: parent
                    height: 30
                    width: footerRow.implicitWidth + 2 * Tokens.appearance.padding.larger
                    radius: Tokens.appearance.rounding.full
                    color: Qt.alpha(Theme.primary, 0.06)

                    Behavior on width {
                        Anim { type: Anim.FastSpatial }
                    }

                    // While fetching, the pill itself fills up as images land.
                    FetchBar {
                        anchors.fill: parent
                        running: root.fetchingHere
                        progress: gridFooter.progress && gridFooter.progress.asked > 0
                            ? gridFooter.progress.got / gridFooter.progress.asked : 0
                        trackColor: Qt.alpha(Theme.primary, 0.06)
                        fillColor: Qt.alpha(Theme.primary, 0.16)
                        sweepColor: Qt.alpha(Theme.primary, 0.14)
                        opacity: root.fetchingHere ? 1 : 0
                        visible: opacity > 0

                        Behavior on opacity {
                            Anim { type: Anim.StandardSmall }
                        }
                    }

                    Row {
                        id: footerRow
                        anchors.centerIn: parent
                        spacing: 6

                        MaterialIcon {
                            anchors.verticalCenter: parent.verticalCenter
                            text: root.fetchingHere ? "cloud_download" : gridFooter.backingOff ? "cloud_off" : "expand_more"
                            fill: root.fetchingHere ? 1 : 0
                            color: Theme.primary
                            font.pointSize: Tokens.appearance.fontSize.small
                        }
                        StyledText {
                            anchors.verticalCenter: parent.verticalCenter
                            color: Theme.on_surface_variant
                            font.pointSize: Tokens.appearance.fontSize.smaller
                            text: {
                                const p = gridFooter.progress;
                                if (root.fetchingHere && p)
                                    return qsTr("Fetching… %1/%2").arg(p.got).arg(p.asked);
                                if (gridFooter.backingOff)
                                    return qsTr("Nothing new right now · f to retry");
                                return qsTr("Scroll for more · f");
                            }
                        }
                    }

                    StateLayer {
                        radius: Tokens.appearance.rounding.full
                        effectColor: Theme.primary
                        acceptsWheel: false
                        onClicked: {
                            root._followArrival = true;
                            root.fetchMore();
                            root.forceActiveFocus();
                        }
                    }
                }
            }
        }

        // --- status line ---------------------------------------------------
        StyledText {
            Layout.fillWidth: true
            elide: Text.ElideMiddle
            color: Wallpapers.error ? Theme.error : Theme.on_surface_variant
            font.pointSize: Tokens.appearance.fontSize.smaller
            text: {
                if (Wallpapers.error)
                    return Wallpapers.error;
                if (!root.selected)
                    return "";
                const s = root.selected;
                return `${root.baseName(s.path)}  ·  ${s.width}×${s.height}`
                    + (root.target.monitors.includes(Wallpapers.primary) ? "" : "  ·  " + qsTr("theme stays (not the primary monitor)"));
            }
        }

        // --- footer --------------------------------------------------------
        RowLayout {
            Layout.fillWidth: true
            // Fixed: its children fill *its* height, which would otherwise make
            // the row compete with the grid for the column's free space.
            Layout.fillHeight: false
            Layout.preferredHeight: 44
            Layout.maximumHeight: 44
            spacing: Tokens.appearance.spacing.smaller

            // Palette: one chip per candidate seed.
            Rectangle {
                id: paletteStrip
                Layout.fillWidth: true
                Layout.fillHeight: true
                radius: Tokens.appearance.rounding.full
                color: Qt.alpha(Theme.primary, 0.12)
                clip: true

                readonly property var candidates: root.palette?.candidates ?? []

                MaterialIcon {
                    id: paletteIcon
                    anchors.left: parent.left
                    anchors.leftMargin: 14
                    anchors.verticalCenter: parent.verticalCenter
                    text: "palette"
                    color: Theme.primary
                }

                Item {
                    id: chips
                    anchors.left: paletteIcon.right
                    anchors.leftMargin: Tokens.appearance.spacing.smaller
                    anchors.verticalCenter: parent.verticalCenter
                    width: chipRow.implicitWidth
                    height: 32

                    readonly property int chipWidth: 50
                    readonly property int chipSpacing: 6

                    // Placeholders while matugen answers.
                    Row {
                        visible: root.palette === undefined && root.selected !== null
                        spacing: chips.chipSpacing

                        Repeater {
                            model: 4

                            Rectangle {
                                width: chips.chipWidth
                                height: chips.height
                                radius: Tokens.appearance.rounding.full
                                color: Qt.alpha(Theme.on_surface, 0.08)

                                SequentialAnimation on opacity {
                                    running: root.palette === undefined
                                    loops: Animation.Infinite
                                    Anim { from: 1; to: 0.4; type: Anim.StandardLarge }
                                    Anim { from: 0.4; to: 1; type: Anim.StandardLarge }
                                }
                            }
                        }
                    }

                    Row {
                        id: chipRow
                        spacing: chips.chipSpacing

                        Repeater {
                            model: paletteStrip.candidates

                            Rectangle {
                                id: chip
                                required property var modelData
                                required property int index

                                width: chips.chipWidth
                                height: chips.height
                                radius: Tokens.appearance.rounding.full
                                color: chip.modelData.surface
                                // Too dark/grey to carry a hue: set-theme skips
                                // these unless pinned.
                                opacity: chip.modelData.usable ? 1 : 0.55

                                Row {
                                    anchors.centerIn: parent
                                    spacing: -5

                                    Repeater {
                                        model: [chip.modelData.primary, chip.modelData.secondary, chip.modelData.tertiary]

                                        Rectangle {
                                            required property var modelData
                                            width: 16
                                            height: 16
                                            radius: 8
                                            color: modelData
                                            border.width: 1.5
                                            border.color: chip.modelData.surface
                                        }
                                    }
                                }

                                StateLayer {
                                    radius: Tokens.appearance.rounding.full
                                    effectColor: chip.modelData.primary
                                    acceptsWheel: false
                                    onClicked: {
                                        root.seedChoice = chip.index;
                                        root.forceActiveFocus();
                                    }
                                }
                            }
                        }
                    }

                    // Slides to the chosen chip, in that chip's primary.
                    Rectangle {
                        readonly property var chosen: paletteStrip.candidates[root.shownSeed] ?? null
                        visible: chosen !== null
                        x: root.shownSeed * (chips.chipWidth + chips.chipSpacing) - 3
                        y: -3
                        width: chips.chipWidth + 6
                        height: chips.height + 6
                        radius: Tokens.appearance.rounding.full
                        color: "transparent"
                        border.width: 2
                        border.color: chosen?.primary ?? "transparent"

                        Behavior on x {
                            Anim { type: Anim.FastSpatial }
                        }
                        Behavior on border.color {
                            ColorAnimation {
                                duration: Tokens.appearance.animDurations.small
                            }
                        }
                    }
                }

                StyledText {
                    anchors.left: chips.right
                    anchors.leftMargin: Tokens.appearance.spacing.small
                    anchors.right: parent.right
                    anchors.rightMargin: 14
                    anchors.verticalCenter: parent.verticalCenter
                    elide: Text.ElideRight
                    color: Theme.on_surface_variant
                    font.pointSize: Tokens.appearance.fontSize.smaller
                    text: {
                        if (!root.selected)
                            return "";
                        if (root.palette === undefined)
                            return qsTr("Reading palette…");
                        if (root.palette === null)
                            return qsTr("Palette unavailable");
                        const n = paletteStrip.candidates.length;
                        const hue = paletteStrip.candidates[root.shownSeed]?.hue ?? "";
                        let state;
                        if (root.seedChanged)
                            state = root.seedChoice === root.palette.auto ? qsTr("back to automatic on apply") : qsTr("pinned on apply");
                        else
                            state = root.palette.pinned !== null ? qsTr("pinned") : qsTr("automatic");
                        return qsTr("seed %1/%2 · %3 · %4").arg(root.shownSeed + 1).arg(n).arg(hue).arg(state);
                    }
                }
            }

            // Target selector (segmented)
            Rectangle {
                visible: root.targets.length > 1
                Layout.fillHeight: true
                Layout.preferredWidth: targetRow.implicitWidth + 8
                radius: Tokens.appearance.rounding.full
                color: Qt.alpha(Theme.primary, 0.12)

                Rectangle {
                    id: targetHighlight
                    readonly property Item current: targetRow.children[root.targetIndex] ?? null
                    x: 4 + (targetHighlight.current?.x ?? 0)
                    y: 4
                    width: targetHighlight.current?.width ?? 0
                    height: parent.height - 8
                    radius: Tokens.appearance.rounding.full
                    color: Theme.primary

                    Behavior on x {
                        Anim { type: Anim.FastSpatial }
                    }
                    Behavior on width {
                        Anim { type: Anim.FastSpatial }
                    }
                }

                Row {
                    id: targetRow
                    x: 4
                    anchors.verticalCenter: parent.verticalCenter
                    height: parent.height - 8

                    Repeater {
                        model: root.targets

                        Item {
                            id: targetItem
                            required property var modelData
                            required property int index
                            readonly property bool active: targetItem.index === root.targetIndex

                            width: targetContent.implicitWidth + 2 * Tokens.appearance.padding.larger
                            height: targetRow.height

                            Row {
                                id: targetContent
                                anchors.centerIn: parent
                                spacing: 6

                                MaterialIcon {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: targetItem.modelData.icon
                                    fill: targetItem.active ? 1 : 0
                                    color: targetItem.active ? Theme.on_primary : Theme.on_surface_variant
                                    font.pointSize: Tokens.appearance.fontSize.normal
                                }
                                StyledText {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: targetItem.modelData.label
                                    color: targetItem.active ? Theme.on_primary : Theme.on_surface_variant
                                    font.pointSize: Tokens.appearance.fontSize.small
                                }
                            }

                            StateLayer {
                                radius: Tokens.appearance.rounding.full
                                effectColor: Theme.primary
                                onClicked: root.targetIndex = targetItem.index
                            }
                        }
                    }
                }
            }

            // Keep: copy the selected feed image into the library.
            Rectangle {
                visible: root.selected !== null && Wallpapers.isFeedImage(root.selected.path)
                Layout.fillHeight: true
                Layout.preferredWidth: height
                radius: Tokens.appearance.rounding.full
                color: Qt.alpha(Theme.primary, 0.12)

                IconButton {
                    anchors.fill: parent
                    icon: "keep"
                    label: qsTr("Keep in the library (s)")
                    iconSize: Tokens.appearance.fontSize.large
                    onClicked: root.keepSelected()
                }
            }

            // Random
            Rectangle {
                Layout.fillHeight: true
                Layout.preferredWidth: height
                radius: Tokens.appearance.rounding.full
                color: Qt.alpha(Theme.primary, 0.12)

                IconButton {
                    anchors.fill: parent
                    icon: "shuffle"
                    label: root.isFeed ? qsTr("A fresh one from the feed (r)") : qsTr("Random from this folder (r)")
                    iconSize: Tokens.appearance.fontSize.large
                    enabled: root.folder !== null
                    onClicked: root.randomize()
                }
            }

            // Apply
            Rectangle {
                id: applyButton
                Layout.fillHeight: true
                Layout.preferredWidth: applyContent.implicitWidth + 2 * Tokens.appearance.padding.larger + 8
                radius: Tokens.appearance.rounding.full
                color: Theme.primary
                opacity: root.selected ? 1 : 0.38

                Row {
                    id: applyContent
                    anchors.centerIn: parent
                    spacing: 6

                    MaterialIcon {
                        id: applyIcon
                        anchors.verticalCenter: parent.verticalCenter
                        text: Wallpapers.busy ? "progress_activity" : "wallpaper"
                        fill: 1
                        color: Theme.on_primary
                        font.pointSize: Tokens.appearance.fontSize.normal

                        // Busy: the same scale pulse as the dictation widget.
                        SequentialAnimation on scale {
                            running: Wallpapers.busy
                            loops: Animation.Infinite
                            onRunningChanged: if (!running) applyIcon.scale = 1
                            Anim { to: 1.25; type: Anim.Standard }
                            Anim { to: 1; type: Anim.Standard }
                        }
                    }
                    StyledText {
                        anchors.verticalCenter: parent.verticalCenter
                        text: qsTr("Apply")
                        color: Theme.on_primary
                        font.pointSize: Tokens.appearance.fontSize.small
                        font.weight: Font.DemiBold
                    }
                }

                StateLayer {
                    radius: Tokens.appearance.rounding.full
                    effectColor: Theme.on_primary
                    onClicked: {
                        root.applySelected();
                        root.forceActiveFocus();
                    }
                }
            }
        }
    }
}
