// Fixed values that should come from style/. style-baseline.json lists the ones
// that were already there; a file may only lose them. After removing some:
//     UPDATE_STYLE_BASELINE=1 bun test style
import { expect, test } from "bun:test";
import { readFileSync, writeFileSync } from "fs";
import { join } from "path";

const root = join(import.meta.dir, "..");
const baselineFile = join(import.meta.dir, "style-baseline.json");
const N = String.raw`-?(?:0*[1-9]\d*(?:\.\d+)?|0?\.\d+)`; // any number but 0

const RULES = {
    duration: new RegExp(String.raw`\bduration: *${N}`, "g"),
    easing: /\bEasing\.\w+/g,
    animation: /\b(?:Number|Color|Property|Spring|Smoothed|Rotation|Opacity|Scale|X|Y)(?:Animation|Animator)\b *(?:on \w+ *)?\{/g,
    radius: new RegExp(String.raw`\b(?:\w+R|r)adius: *${N}`, "g"),
    space: new RegExp(String.raw`\b(?:spacing|margins|\w+(?:Margin|Spacing|Padding)|padding): *${N}`, "g"),
    font: new RegExp(String.raw`\b(?:pointSize|pixelSize): *${N}`, "g"),
    // From 10 up: less than that is a line or a dot.
    height: new RegExp(String.raw`(?<!sourceSize\.)\b(?:height|implicitHeight|cellHeight|Layout\.\w+Height|\w+(?:Row|Card|Bar)Height|cardHeight): *\d{2,}\b`, "g"),
    alpha: new RegExp(String.raw`\bQt\.(?:alpha|rgba)\(.*?${N}\)`, "g"),
    color: /"#[0-9a-fA-F]{3,8}"/g,
};

function count(source) {
    const code = source.replace(/\/\*[\s\S]*?\*\//g, "").replace(/(^|\s)\/\/.*$/gm, "");
    const found = {};
    for (const [rule, pattern] of Object.entries(RULES)) {
        const n = (code.match(pattern) ?? []).length;
        if (n)
            found[rule] = n;
    }
    return found;
}

test("the rules see what they should", () => {
    expect(count('NumberAnimation { duration: 200; easing.type: Easing.OutCubic }')).toEqual({ duration: 1, easing: 1, animation: 1 });
    expect(count("anchors.margins: 6\nspacing: 0\nradius: Surfaces.menu.radius // radius: 4")).toEqual({ space: 1 });
    expect(count("color: Qt.alpha(Theme.primary, 0.12)\nfont.pointSize: 9")).toEqual({ alpha: 1, font: 1 });
    expect(count("implicitHeight: 36\nLayout.preferredHeight: Tokens.size.row\nheight: 1")).toEqual({ height: 1 });
});

test("no new fixed looks or timings", () => {
    const now = {};
    for (const file of [...new Bun.Glob("**/*.qml").scanSync(root)].sort()) {
        if (/^(style|tests)\//.test(file))
            continue;
        const found = count(readFileSync(join(root, file), "utf8"));
        if (Object.keys(found).length)
            now[file] = found;
    }
    if (process.env.UPDATE_STYLE_BASELINE)
        writeFileSync(baselineFile, JSON.stringify(now, null, 1) + "\n");
    const allowed = JSON.parse(readFileSync(baselineFile, "utf8"));

    const added = [], stale = [];
    for (const file of new Set([...Object.keys(now), ...Object.keys(allowed)]))
        for (const rule of Object.keys(RULES)) {
            const n = now[file]?.[rule] ?? 0, max = allowed[file]?.[rule] ?? 0;
            if (n > max)
                added.push(`${file}: ${rule} ${n}, ${max} allowed. Use an Anim type, Tokens or Surfaces`);
            else if (n < max)
                stale.push(`${file}: ${rule} is down to ${n} from ${max}. Update the baseline`);
        }
    expect(added).toEqual([]);
    expect(stale).toEqual([]);
});
