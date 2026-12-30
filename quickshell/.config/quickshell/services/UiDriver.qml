pragma Singleton
import QtQuick
import Quickshell

import "../util/KeyCombo.js" as KeyCombo

// Drives the shell's own UI the way a hand would, for `qs ipc call ui ...`:
// lists what is on screen and can be operated, and sends real pointer and key
// events to it. The events go through the same handlers as the user's, inside
// this process only: the pointer doesn't move and no other app sees them.
//
// Windows join by declaring a components/UiWindow. Nothing here knows about a
// particular panel; elements are found by walking the item tree, so a new
// button is reachable without registering it.
Singleton {
    id: root

    // UiWindow items, in creation order.
    property var _windows: []

    // Component state worth reporting next to an element.
    readonly property var _stateProps: ["checked", "selected", "isSelected", "isCurrent", "expanded", "active", "highlighted", "replyOpen", "busy"]

    function register(marker: Item): void {
        root._windows = [...root._windows, marker];
    }

    function unregister(marker: Item): void {
        root._windows = root._windows.filter(w => w && w !== marker);
    }

    // ---- Windows --------------------------------------------------------

    function _shown(marker: Item): bool {
        return (marker?.active ?? false) && (marker.Window.window?.visible ?? false);
    }

    function windows(): var {
        return root._windows.filter(w => w).map(w => ({
            name: w.name,
            visible: root._shown(w),
            settled: root._shown(w) && w.settled,
            guarded: w.guarded,
            screen: w.Window.window?.screen?.name ?? w.Screen.name,
            width: w.Window.width,
            height: w.Window.height
        }));
    }

    // "" is whatever is on top: an open menu, else the open panel.
    function _window(name: string): var {
        const shown = root._windows.filter(w => root._shown(w));
        if (name === "")
            return shown.filter(w => w.level > 0).sort((a, b) => b.level - a.level)[0] ?? null;
        // Several flyouts share a name: the last one opened is the deepest.
        return shown.filter(w => w.name === name).pop() ?? null;
    }

    function _rootItem(marker: Item): Item {
        let item = marker;
        while (item.parent)
            item = item.parent;
        return item;
    }

    // ---- Elements -------------------------------------------------------

    // "PowerButton_QMLTYPE_12(0x55..)" -> "PowerButton"; "QQuickText(0x..)" -> "QQuickText".
    function _type(object: var): string {
        return String(object).split("(")[0].replace(/_QML(TYPE)?_\d+$/, "").split("_QMLTYPE")[0];
    }

    function _kind(item: Item, type: string): string {
        switch (type) {
        case "StateLayer":
            return "button";
        case "StyledSlider":
            return "slider";
        case "QQuickTextInput":
        case "QQuickTextEdit":
            return "input";
        case "QQuickMouseArea":
            return "area";
        }
        if (item.contentY !== undefined && item.flicking !== undefined)
            return "scroll";
        const handlers = Array.from(item.resources ?? []).map(r => root._type(r));
        if (handlers.includes("QQuickTapHandler"))
            return "card";
        return "";
    }

    function _secret(item: Item): bool {
        return item.echoMode !== undefined && item.echoMode !== TextInput.Normal;
    }

    // Visible words inside an item, for the ones without a name of their own.
    function _texts(item: Item, icons: bool, out: var): var {
        if (out.length >= 6 || !item.visible)
            return out;
        const type = root._type(item);
        if (type === "QQuickTextInput" || type === "QQuickTextEdit")
            return out;
        // An icon's text is its glyph's name: only worth it when there are no words.
        if (type === "MaterialIcon" && !icons)
            return out;
        if (typeof item.text === "string" && item.text !== "" && item.font !== undefined)
            out.push(item.text.replace(/<[^>]*>/g, "").replace(/\s+/g, " ").slice(0, 80));
        for (const child of Array.from(item.children))
            root._texts(child, icons, out);
        return out;
    }

    // An explicit `uiName` wins, then the component's `label`, then the text the
    // element covers (a button's fill layer has none itself: its parent's).
    function _label(e: var): string {
        const candidates = e.kind === "button" || e.kind === "area" ? [e.item, e.item.parent, e.owner] : [e.item];
        for (const candidate of candidates) {
            for (const name of [candidate?.uiName, candidate?.label]) {
                if (typeof name === "string" && name !== "")
                    return name;
            }
        }
        switch (e.kind) {
        case "link":
            return e.link;
        case "input":
            return e.item.Accessible.name;
        case "card":
            return root._texts(e.item, false, []).join(" ");
        case "button":
        case "area":
            for (const icons of [false, true]) {
                for (let at = e.item.parent, i = 0; at && i < 2; at = at.parent, i++) {
                    const texts = root._texts(at, icons, []);
                    if (texts.length > 0)
                        return texts.join(" ");
                    if (at === e.owner)
                        break;
                }
            }
        }
        return "";
    }

    // The part of an item inside every clipping ancestor, in window
    // coordinates; null when nothing of it shows.
    function _visibleRect(item: Item): var {
        const top = item.mapToItem(null, 0, 0);
        let r = { x: top.x, y: top.y, right: top.x + item.width, bottom: top.y + item.height };
        for (let at = item.parent; at; at = at.parent) {
            if (!at.clip && at.parent)
                continue;
            const o = at.mapToItem(null, 0, 0);
            r = {
                x: Math.max(r.x, o.x), y: Math.max(r.y, o.y),
                right: Math.min(r.right, o.x + at.width), bottom: Math.min(r.bottom, o.y + at.height)
            };
        }
        return r.right - r.x >= 1 && r.bottom - r.y >= 1 ? r : null;
    }

    function _collect(item: Item, path: var, owner: Item, out: var): void {
        // Faded-out pages stay in the tree, but nobody can see to click them.
        if (!item.visible || item.opacity === 0)
            return;
        const type = root._type(item);
        const kind = root._kind(item, type);
        const custom = !type.startsWith("QQuick") && !type.startsWith("Proxy");
        const nextPath = custom ? [...path, type] : path;
        if (kind !== "")
            out.push({ item: item, kind: kind, owner: owner, path: type === "StateLayer" ? path : nextPath });
        else if (item.linkAt !== undefined && /<a\s/i.test(item.text))
            root._collectLinks(item, path, owner, out);
        // A slider's own MouseArea is the slider.
        if (["slider", "button", "input", "area"].includes(kind))
            return;
        const nextOwner = custom ? item : owner;
        for (const child of Array.from(item.children))
            root._collect(child, nextPath, nextOwner, out);
    }

    // Links in a text aren't items: found by probing it.
    function _collectLinks(item: Item, path: var, owner: Item, out: var): void {
        const seen = [];
        for (let y = 4; y < item.height; y += 6) {
            for (let x = 2; x < item.width; x += 4) {
                const link = item.linkAt(x, y);
                if (link === "" || seen.includes(link))
                    continue;
                seen.push(link);
                out.push({ item: item, kind: "link", owner: owner, path: path, link: link, at: Qt.point(x + 2, y) });
            }
        }
    }

    // Where to point at an element: its middle, or for one with others on top
    // (a card and its buttons) the first spot that is its own.
    function _spot(e: var, rect: var, all: var): var {
        if (e.at) {
            const p = e.item.mapToItem(null, e.at.x, e.at.y);
            return p.x >= rect.x && p.x <= rect.right && p.y >= rect.y && p.y <= rect.bottom ? p : null;
        }
        const middle = { x: (rect.x + rect.right) / 2, y: (rect.y + rect.bottom) / 2 };
        if (e.kind !== "card" && e.kind !== "scroll" && e.kind !== "button")
            return middle;
        const later = all.slice(all.indexOf(e) + 1).filter(o => o.kind !== "scroll" && o.item !== e.item && o.item.enabled
            && !(o.kind === "area" && !(o.item.acceptedButtons & Qt.LeftButton)));
        const above = later.map(o => root._visibleRect(o.item)).filter(r => r);
        const free = p => !above.some(r => p.x >= r.x && p.x <= r.right && p.y >= r.y && p.y <= r.bottom);
        if (free(middle))
            return middle;
        for (const fy of [0.5, 0.25, 0.75, 0.08, 0.92]) {
            for (const fx of [0.5, 0.25, 0.75, 0.05, 0.95]) {
                const p = { x: rect.x + (rect.right - rect.x) * fx, y: rect.y + (rect.bottom - rect.y) * fy };
                if (free(p))
                    return p;
            }
        }
        return e.kind === "scroll" ? middle : null;
    }

    // Elements with their ids: the components they sit in, numbered when
    // several share them ("MainPage/RadioTile/StyledSwitch#2").
    function _elements(marker: Item): var {
        const found = [];
        root._collect(root._rootItem(marker), [], null, found);
        const seen = {};
        for (const e of found) {
            const base = e.path.length > 0 ? e.path.slice(-3).join("/") + (e.kind === "button" ? "" : ":" + e.kind) : e.kind;
            seen[base] = (seen[base] ?? 0) + 1;
            e.id = `${base}#${seen[base]}`;
            e.label = marker.guarded && e.kind === "input" ? "" : root._label(e);
        }
        return found;
    }

    function _describe(marker: Item, e: var): var {
        const item = e.item;
        const pos = item.mapToItem(null, 0, 0);
        const result = {
            id: e.id, kind: e.kind, label: e.label,
            x: Math.round(pos.x), y: Math.round(pos.y), width: Math.round(item.width), height: Math.round(item.height),
            enabled: item.enabled, onScreen: root._visibleRect(item) !== null
        };
        if (e.kind === "slider")
            result.value = item.value;
        if (e.kind === "input") {
            result.focused = item.activeFocus;
            if (marker.guarded || root._secret(item))
                result.secret = true;
            else
                result.text = item.text;
        }
        if (e.kind === "scroll") {
            result.contentX = Math.round(item.contentX);
            result.contentY = Math.round(item.contentY);
            result.contentWidth = Math.round(item.contentWidth);
            result.contentHeight = Math.round(item.contentHeight);
            if (item.currentIndex !== undefined) {
                result.currentIndex = item.currentIndex;
                result.count = item.count;
            }
        }
        for (const owner of [item.parent, e.owner]) {
            // A Loader's own `active` says nothing.
            if (root._type(owner) === "QQuickLoader")
                continue;
            for (const name of root._stateProps) {
                if (typeof owner?.[name] === "boolean" && result[name] === undefined)
                    result[name] = owner[name];
            }
        }
        return result;
    }

    function tree(window: string): var {
        const marker = root._window(window);
        if (!marker)
            return root._noWindow(window);
        return { ok: true, window: marker.name, settled: marker.settled, info: marker.info, elements: root._elements(marker).map(e => root._describe(marker, e)) };
    }

    function _noWindow(name: string): var {
        return { ok: false, error: name === "" ? "nothing is open" : `window "${name}" is not on screen`,
            windows: root._windows.filter(w => root._shown(w)).map(w => w.name) };
    }

    // By id, else exact label, else part of a label. More than one match is an
    // error, never a guess: the wrong one could be "Shut down".
    function _find(marker: Item, selector: string): var {
        const all = root._elements(marker);
        const wanted = selector.toLowerCase();
        let hits = all.filter(e => e.id === selector);
        if (hits.length === 0)
            hits = all.filter(e => e.label.toLowerCase() === wanted);
        if (hits.length === 0 && wanted !== "")
            hits = all.filter(e => e.label.toLowerCase().includes(wanted));
        if (hits.length === 1)
            return { ok: true, element: hits[0], all: all };
        return { ok: false, error: hits.length === 0 ? `no element matches "${selector}"` : `"${selector}" matches ${hits.length} elements`,
            matches: hits.map(e => ({ id: e.id, label: e.label })) };
    }

    // ---- Events ---------------------------------------------------------

    // QtTest's event sender, created on first use (the shell never loads the
    // module otherwise). It types into the window of the item it belongs to.
    function _sender(marker: Item): var {
        if (!marker._sender)
            marker._sender = Qt.createQmlObject("import QtTest; TestEvent {}", marker);
        return marker._sender;
    }

    // Resolves a window and element and hands `act` the event sender, the
    // top item and a point in it: {x, y} in window coordinates.
    function _point(window: string, selector: string, act: var): var {
        const marker = root._window(window);
        if (!marker)
            return root._noWindow(window);
        if (marker.guarded)
            return { ok: false, error: `"${marker.name}" doesn't take input over IPC` };
        const found = root._find(marker, selector);
        if (!found.ok)
            return found;
        const e = found.element;
        if (!e.item.enabled)
            return { ok: false, error: `${e.id} is disabled`, id: e.id };
        root._reveal(e.item);
        const rect = root._visibleRect(e.item);
        if (!rect)
            return { ok: false, error: `${e.id} is out of view` + (marker.settled ? "" : " (still opening)"), id: e.id };
        const spot = root._spot(e, rect, found.all);
        if (!spot)
            return { ok: false, error: `${e.id} is covered by other elements`, id: e.id };
        const result = { ok: true, window: marker.name, id: e.id, label: e.label };
        act(root._sender(marker), root._rootItem(marker), spot, e.item);
        return result;
    }

    // Scrolls the views around an item until it shows, as one would.
    function _reveal(item: Item): void {
        for (let view = item.parent; view; view = view.parent) {
            if (view.contentY === undefined || view.contentItem === undefined || view.flicking === undefined)
                continue;
            const p = item.mapToItem(view, 0, 0);
            if (p.y < 0)
                view.contentY += p.y;
            else if (p.y + item.height > view.height)
                view.contentY += Math.min(p.y, p.y + item.height - view.height);
            if (p.x < 0)
                view.contentX += p.x;
            else if (p.x + item.width > view.width)
                view.contentX += Math.min(p.x, p.x + item.width - view.width);
        }
    }

    // Leaves the window, so nothing stays hovered (a hovered toast never
    // times out).
    function _leave(sender: var, top: Item): void {
        sender.mouseMove(top, -1, -1, -1, Qt.NoButton, Qt.NoModifier);
    }

    function click(window: string, selector: string, button: string): var {
        const code = { "": Qt.LeftButton, left: Qt.LeftButton, right: Qt.RightButton, middle: Qt.MiddleButton }[button];
        if (code === undefined)
            return { ok: false, error: `unknown button "${button}" (left | right | middle)` };
        return root._point(window, selector, (sender, top, p) => {
            sender.mouseMove(top, p.x, p.y, -1, Qt.NoButton, Qt.NoModifier);
            sender.mousePress(top, p.x, p.y, code, Qt.NoModifier, -1);
            sender.mouseRelease(top, p.x, p.y, code, Qt.NoModifier, -1);
            root._leave(sender, top);
        });
    }

    // Stays there until `unhover` or the next pointer event.
    function hover(window: string, selector: string): var {
        return root._point(window, selector, (sender, top, p) => {
            // Two moves: views that follow the pointer ignore the first one.
            sender.mouseMove(top, p.x - 1, p.y, -1, Qt.NoButton, Qt.NoModifier);
            sender.mouseMove(top, p.x, p.y, -1, Qt.NoButton, Qt.NoModifier);
        });
    }

    function unhover(window: string): var {
        const marker = root._window(window);
        if (!marker)
            return root._noWindow(window);
        root._leave(root._sender(marker), root._rootItem(marker));
        return { ok: true, window: marker.name };
    }

    // steps: wheel notches, up/right positive.
    function wheel(window: string, selector: string, steps: int, horizontal: bool): var {
        return root._point(window, selector, (sender, top, p, item) => {
            // A view takes events of the same instant as one, so it gets a
            // single big turn; what counts notches (volume) gets them apart.
            const notches = Math.min(Math.abs(steps), 100);
            const view = item.contentY !== undefined;
            const delta = (steps > 0 ? 120 : -120) * (view ? notches : 1);
            for (let i = 0; i < (view ? 1 : notches); i++)
                sender.mouseWheel(top, p.x, p.y, Qt.NoButton, Qt.NoModifier, horizontal ? delta : 0, horizontal ? 0 : delta, -1);
            root._leave(sender, top);
        });
    }

    function drag(window: string, selector: string, dx: int, dy: int): var {
        return root._point(window, selector, (sender, top, p) => {
            const steps = 10;
            sender.mousePress(top, p.x, p.y, Qt.LeftButton, Qt.NoModifier, -1);
            for (let i = 1; i <= steps; i++)
                sender.mouseMove(top, p.x + dx * i / steps, p.y + dy * i / steps, -1, Qt.LeftButton, Qt.NoModifier);
            sender.mouseRelease(top, p.x + dx, p.y + dy, Qt.LeftButton, Qt.NoModifier, -1);
            root._leave(sender, top);
        });
    }

    // Presses a slider's track at `value` (0..1).
    function slide(window: string, selector: string, value: real): var {
        let error = "";
        const result = root._point(window, selector, (sender, top, p, item) => {
            if (item.handleSize === undefined) {
                error = "not a slider";
                return;
            }
            const x = item.handleSize / 2 + Math.max(0, Math.min(value, 1)) * (item.width - item.handleSize);
            const at = item.mapToItem(null, x, item.height / 2);
            sender.mousePress(top, at.x, at.y, Qt.LeftButton, Qt.NoModifier, -1);
            sender.mouseRelease(top, at.x, at.y, Qt.LeftButton, Qt.NoModifier, -1);
            root._leave(sender, top);
        });
        return error === "" ? result : { ok: false, error: `${result.id} is ${error}`, id: result.id };
    }

    // The window for key events, or what's wrong with it.
    function _keyboard(window: string): var {
        const marker = root._window(window);
        if (!marker)
            return root._noWindow(window);
        if (marker.guarded)
            return { ok: false, error: `"${marker.name}" doesn't take input over IPC` };
        const focused = marker.Window.activeFocusItem;
        if (!focused)
            return { ok: false, error: `nothing in "${marker.name}" has the keyboard` };
        return { ok: true, marker: marker, focused: focused };
    }

    function key(window: string, combo: string): var {
        const target = root._keyboard(window);
        if (!target.ok)
            return target;
        const parsed = KeyCombo.parse(combo, Qt);
        if (!parsed)
            return { ok: false, error: `unknown key "${combo}"` };
        const sender = root._sender(target.marker);
        if (parsed.char !== "")
            sender.keyClickChar(parsed.char, Qt.NoModifier, -1);
        else
            sender.keyClick(parsed.key, parsed.modifiers, -1);
        return { ok: true, window: target.marker.name };
    }

    // Types into the focused field.
    function type(window: string, text: string): var {
        const target = root._keyboard(window);
        if (!target.ok)
            return target;
        const field = target.focused;
        if (field.cursorPosition === undefined)
            return { ok: false, error: `no text field in "${target.marker.name}" has the keyboard` };
        const sender = root._sender(target.marker);
        for (const char of text) {
            if (KeyCombo.typeable(char))
                sender.keyClickChar(char, Qt.NoModifier, -1);
            else
                field.insert(field.cursorPosition, char);
        }
        return { ok: true, window: target.marker.name };
    }
}
