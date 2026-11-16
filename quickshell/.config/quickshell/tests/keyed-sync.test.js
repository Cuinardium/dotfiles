import { describe, expect, test } from "bun:test";
import { fakeModel, load } from "./load.js";

const { sync } = load("util/KeyedSync.js", ["sync"]);

const id = x => x;
const row = k => ({ k });
const rowKey = r => r.k;

function run(before, after, update) {
    const model = fakeModel(before.map(row));
    const inserted = sync(model, after, id, rowKey, row, update);
    return { keys: model.data.map(rowKey), ops: model.ops, inserted };
}

describe("KeyedSync.sync", () => {
    test("ends up mirroring the items", () => {
        const cases = [
            [[], ["a", "b"]],
            [["a", "b"], []],
            [["a", "b", "c"], ["c", "a", "b"]],
            [["a", "b", "c"], ["b", "d", "a"]],
            [["x", "a", "y", "b"], ["a", "b", "z"]],
        ];
        for (const [before, after] of cases)
            expect(run(before, after).keys).toEqual(after);
    });

    test("nothing to do when already in line", () => {
        expect(run(["a", "b"], ["a", "b"]).ops).toEqual([]);
    });

    test("an append only inserts", () => {
        const r = run(["a", "b"], ["a", "b", "c", "d"]);
        expect(r.ops).toEqual([["insert", 2], ["insert", 3]]);
        expect(r.inserted).toBe(2);
    });

    test("surviving rows move instead of being recreated", () => {
        const r = run(["a", "b", "c"], ["c", "a", "b"]);
        expect(r.ops.every(op => op[0] === "move")).toBe(true);
        expect(r.inserted).toBe(0);
    });

    // The wallpaper grid's placeholders are keyed by position: when an image
    // lands, the last placeholder key goes and the image takes the first one's
    // place, so the rest slide along.
    test("an arrival takes the first placeholder's place", () => {
        const r = run(["img1", "sk0", "sk1", "sk2"], ["img1", "img2", "sk0", "sk1"]);
        expect(r.keys).toEqual(["img1", "img2", "sk0", "sk1"]);
        expect(r.ops).toEqual([["remove", 3], ["insert", 1]]);
    });

    test("update sees every row that stays, at its final index", () => {
        const seen = [];
        run(["a", "b", "c"], ["c", "x", "a"], (i, item) => seen.push([i, item]));
        expect(seen).toEqual([[0, "c"], [2, "a"]]);
    });
});
