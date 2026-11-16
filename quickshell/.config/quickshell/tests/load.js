// Loads a QML JavaScript library (`.pragma library`) as a plain module, so the
// pure ones can be tested with `bun test` without a QML engine.
import { readFileSync } from "node:fs";
import { join } from "node:path";

const root = join(import.meta.dir, "..");

// path: relative to the config root. names: the functions to export.
export function load(path, names) {
    const source = readFileSync(join(root, path), "utf8")
        .split("\n")
        .filter(line => !line.startsWith(".pragma") && !line.startsWith(".import"))
        .join("\n");
    return new Function(`${source}\nreturn { ${names.join(", ")} };`)();
}

// A ListModel stand-in: an array of rows behind the same methods.
export function fakeModel(rows = []) {
    const data = rows.slice();
    const ops = [];
    return {
        data,
        ops,
        get count() {
            return data.length;
        },
        get(i) {
            return data[i];
        },
        remove(i) {
            ops.push(["remove", i]);
            data.splice(i, 1);
        },
        move(from, to, n) {
            ops.push(["move", from, to]);
            data.splice(to, 0, ...data.splice(from, n));
        },
        insert(i, row) {
            ops.push(["insert", i]);
            data.splice(i, 0, row);
        },
    };
}
