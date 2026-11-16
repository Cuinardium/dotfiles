import { describe, expect, test } from "bun:test";
import { load } from "./load.js";

const { merge } = load("util/StableOrder.js", ["merge"]);

const img = (path, width = 0) => ({ path, width });
const paths = list => list.map(i => i.path);
const byPath = i => i.path;

describe("StableOrder.merge", () => {
    test("nothing before: the re-read's order", () => {
        expect(paths(merge([], [img("a"), img("b")], byPath))).toEqual(["a", "b"]);
    });

    // A fetch appends images as they arrive; the listing after it orders them
    // by mtime, which parallel takes don't follow.
    test("a re-read in another order doesn't move anything", () => {
        const shown = [img("old"), img("d8"), img("8f"), img("75")];
        const listing = [img("old"), img("75"), img("8f"), img("d8")];
        expect(paths(merge(shown, listing, byPath))).toEqual(["old", "d8", "8f", "75"]);
    });

    test("new items go last, in the re-read's order", () => {
        expect(paths(merge([img("a")], [img("c"), img("a"), img("b")], byPath))).toEqual(["a", "c", "b"]);
    });

    test("items gone from the re-read are dropped", () => {
        expect(paths(merge([img("a"), img("b"), img("c")], [img("c"), img("a")], byPath))).toEqual(["a", "c"]);
    });

    test("the re-read's data wins", () => {
        expect(merge([img("a", 0)], [img("a", 1920)], byPath)[0].width).toBe(1920);
    });
});
