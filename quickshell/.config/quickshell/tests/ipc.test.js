import { describe, expect, test } from "bun:test";
import { load } from "./load.js";

const KeyCombo = load("util/KeyCombo.js", ["parse", "typeable", "NAMED", "MODIFIERS"]);
const Reply = load("util/IpcReply.js", ["ok", "fail", "wanted", "pick"]);

// Stands for the Qt object.
const keys = Object.fromEntries(KeyCombo.NAMED.map(n => ["Key_" + n, n]));
const parse = combo => KeyCombo.parse(combo, keys);
const { ctrl, shift } = KeyCombo.MODIFIERS;

describe("KeyCombo.parse", () => {
    test("a plain character is typed", () => {
        expect(parse("a")).toEqual({ key: 65, modifiers: 0, char: "a" });
    });

    test("a named key, in any case or by its alias", () => {
        expect(parse("down").key).toBe("Down");
        expect(parse("Esc").key).toBe("Escape");
        expect(parse("enter").key).toBe("Return");
    });

    test("modifiers add up, and make a character a shortcut", () => {
        expect(parse("Ctrl+shift+Delete")).toEqual({ key: "Delete", modifiers: ctrl | shift, char: "" });
        expect(parse("ctrl+j")).toEqual({ key: 74, modifiers: ctrl, char: "" });
    });

    test("plus is a key too", () => {
        expect(parse("+")).toEqual({ key: 43, modifiers: 0, char: "+" });
        expect(parse("ctrl++")).toEqual({ key: 43, modifiers: ctrl, char: "" });
    });

    test("shift+Tab is what a keyboard sends for it", () => {
        expect(parse("ctrl+shift+Tab").key).toBe("Backtab");
    });

    // QtTest aborts the shell on a key it doesn't know.
    test("anything QtTest can't type is refused", () => {
        for (const combo of ["", "ctrl+", "ñ", "Ñ", "\n", "F13", "hyper+a", "Nope"])
            expect(parse(combo)).toBeNull();
    });
});

describe("IpcReply", () => {
    test("replies always say whether it worked", () => {
        expect(JSON.parse(Reply.ok({ a: 1 }))).toEqual({ ok: true, a: 1 });
        expect(JSON.parse(Reply.fail("no"))).toEqual({ ok: false, error: "no" });
    });

    test("wanted", () => {
        expect(["on", "off", "toggle", "x"].map(s => Reply.wanted(s, true))).toEqual([true, false, false, null]);
    });

    const items = [{ id: 1, name: "Mic" }, { id: 2, name: "mic" }, { id: 3, name: "Out" }];
    const pick = name => Reply.pick(items, name, i => i.id, i => i.name);

    test("pick goes by id, then by name in any case", () => {
        expect(pick("2").item).toBe(items[1]);
        expect(pick("OUT").item).toBe(items[2]);
    });

    test("pick never guesses", () => {
        expect(pick("mic").item).toBeUndefined();
        expect(pick("mic").error).toContain("matches 2");
        expect(pick("x").error).toContain("not found");
    });
});
