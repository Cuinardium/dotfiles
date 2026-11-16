import { describe, expect, test } from "bun:test";
import { load } from "./load.js";

const Calc = load("services/launcher/Calc.js", ["evaluate", "looksLikeMath"]);
const Fuzzy = load("services/launcher/FuzzyMatch.js", ["match", "terms", "highlight"]);

describe("Calc.evaluate", () => {
    test("precedence and parentheses", () => {
        expect(Calc.evaluate("2+3*4").text).toBe("14");
        expect(Calc.evaluate("(2+3)*4").text).toBe("20");
    });

    test("errors are values, not throws", () => {
        expect(Calc.evaluate("").ok).toBe(false);
        expect(Calc.evaluate("1/0")).toEqual({ ok: false, error: "Division by zero" });
        expect(Calc.evaluate("2+").ok).toBe(false);
    });

    test("float noise is trimmed", () => {
        expect(Calc.evaluate("0.1+0.2").text).toBe("0.3");
    });
});

describe("Calc.looksLikeMath", () => {
    test("arithmetic qualifies, app names don't", () => {
        expect(Calc.looksLikeMath("2+2")).toBe(true);
        expect(Calc.looksLikeMath("7zip")).toBe(false);
        expect(Calc.looksLikeMath("f-1")).toBe(false);
        expect(Calc.looksLikeMath("firefox")).toBe(false);
    });
});

describe("FuzzyMatch", () => {
    const match = (q, text) => Fuzzy.match(q, text, text.toLowerCase());

    test("subsequence or nothing", () => {
        expect(match("ffx", "Firefox")).not.toBeNull();
        expect(match("xff", "Firefox")).toBeNull();
    });

    test("indices point at the matched chars", () => {
        const text = "Visual Studio Code";
        const m = match("vsc", text);
        expect(m.indices.map(i => text[i].toLowerCase()).join("")).toBe("vsc");
    });

    test("word starts beat the middle of a word", () => {
        expect(match("sc", "Studio Code").score).toBeGreaterThan(match("sc", "Disco").score);
    });

    test("terms split on whitespace, lowercased", () => {
        expect(Fuzzy.terms("  Foo  BAR ")).toEqual(["foo", "bar"]);
    });

    test("highlight escapes markup", () => {
        expect(Fuzzy.highlight("<b>", [], "red")).toBe("&lt;b&gt;");
        expect(Fuzzy.highlight("ab", [0], "red")).toBe('<font color="red"><b>a</b></font>b');
    });
});
