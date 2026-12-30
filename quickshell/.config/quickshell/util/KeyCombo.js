.pragma library

// Parses "ctrl+shift+Delete", "Down", "a", "ctrl++" into what a key event
// needs. `keys` maps "Key_*" names to codes (the Qt object, in QML).

const MODIFIERS = {
    shift: 0x02000000,
    ctrl: 0x04000000,
    control: 0x04000000,
    alt: 0x08000000,
    super: 0x10000000,
    meta: 0x10000000
};

const ALIASES = {
    esc: "Escape",
    enter: "Return",
    del: "Delete",
    ins: "Insert",
    pgup: "PageUp",
    pgdown: "PageDown",
    bksp: "Backspace"
};

// The named keys on offer. A fixed list: QtTest aborts the whole process on a
// key it has no character for.
const NAMED = ["Escape", "Return", "Enter", "Tab", "Backtab", "Backspace", "Delete", "Insert", "Space",
    "Up", "Down", "Left", "Right", "Home", "End", "PageUp", "PageDown",
    "F1", "F2", "F3", "F4", "F5", "F6", "F7", "F8", "F9", "F10", "F11", "F12"];

// Whether QtTest can type the character (the same abort, outside ASCII).
function typeable(char) {
    return char.length === 1 && char >= " " && char <= "~";
}

// {key, modifiers, char} (char: "" unless it's a plain typed character), or
// null when it isn't a key.
function parse(combo, keys) {
    let rest = combo;
    let modifiers = 0;
    for (;;) {
        const plus = rest.indexOf("+");
        // A leading "+" is the key itself.
        if (plus <= 0)
            break;
        const modifier = MODIFIERS[rest.slice(0, plus).toLowerCase()];
        if (modifier === undefined)
            break;
        modifiers |= modifier;
        rest = rest.slice(plus + 1);
    }
    if (rest.length === 0)
        return null;
    if (rest.length === 1) {
        if (!typeable(rest))
            return null;
        // Qt's codes for these are the uppercase characters.
        return { key: rest.toUpperCase().charCodeAt(0), modifiers: modifiers, char: modifiers === 0 ? rest : "" };
    }
    const wanted = ALIASES[rest.toLowerCase()] ?? rest;
    let name = NAMED.find(n => n.toLowerCase() === wanted.toLowerCase());
    // What a keyboard sends for it.
    if (name === "Tab" && modifiers & MODIFIERS.shift)
        name = "Backtab";
    return name ? { key: keys["Key_" + name], modifiers: modifiers, char: "" } : null;
}
