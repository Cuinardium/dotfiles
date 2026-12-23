pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

import "FuzzyMatch.js" as Fuzzy

// Clipboard history for the launcher, read from `cliphist`.
//
// `wl-paste --watch cliphist store` (see autostart.lua) fills the history, so
// the storage format, the dedupe, the item limit and the image bytes are
// cliphist's job. This singleton shells out for two things only:
// `cliphist list` when the mode is entered, and `cliphist decode` to preview an
// image row and to put the exact original bytes back on the clipboard.
//
// Cliphist 0.7.0 (the packaged version) prints `id<TAB>preview` and nothing
// else — `-fields`, timestamps and a mime column are unreleased master
// features — so an image is recognised by its preview, which reads
// `[[ binary data 6 KiB png 96x96 ]]`.
Singleton {
    id: root

    // [{ key, id, text, lower, mime, format, image, imageInfo }], newest first.
    property var entries: []
    property int revision: 0

    // Matches `preview-width` in ~/.config/cliphist/config: longer text is
    // already truncated by cliphist, this only guards the row title.
    readonly property int matchLength: 300

    // Decoded images for the row previews: one file per entry id, so decoding
    // the same entry again overwrites instead of piling up. The runtime dir is
    // a tmpfs, so whatever is left goes away with the session.
    readonly property string decodeDir: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/quickshell-clip"

    // A read was asked for while one was in flight; run it once more after it.
    property bool queued: false

    // --- Public API ---

    // Re-reads the history. Called when the clipboard mode is entered.
    function refresh(): void {
        if (listProc.running) {
            root.queued = true;
            return;
        }
        listProc.running = true;
    }

    function search(text: string): var {
        const terms = Fuzzy.terms(text);
        if (terms.length === 0)
            return root.entries.map(e => row(e, []));

        let results = [];
        for (const e of root.entries) {
            let total = 0;
            let indices = [];
            let matched = true;
            for (const term of terms) {
                const m = Fuzzy.match(term, e.text, e.lower);
                if (!m) {
                    matched = false;
                    break;
                }
                total += m.score;
                indices = indices.concat(m.indices);
            }
            if (matched)
                results.push({
                    entry: e,
                    indices: indices,
                    score: total
                });
        }
        // Equal matches keep history order (sort is stable): newest first.
        results.sort((a, b) => b.score - a.score);
        return results.map(r => row(r.entry, r.indices));
    }

    // --- Internal ---

    function row(e, indices): var {
        return {
            key: e.key,
            icon: e.image !== "" ? "file://" + e.image : "material:content_paste",
            title: e.text,
            titleIndices: indices,
            subtitle: root.subtitle(e),
            preview: { image: e.image, text: e.text, info: e.imageInfo },
            activate: () => root.copy(e)
        };
    }

    // `cliphist decode` gives the original bytes back, so both paths pipe it
    // straight into wl-copy instead of pasting the (truncated) preview.
    function copy(e): void {
        if (e.format !== "")
            Quickshell.execDetached(["sh", "-c", 'cliphist decode "$1" | wl-copy --type "$2"', "sh", e.id, e.mime]);
        else
            Quickshell.execDetached(["sh", "-c", 'cliphist decode "$1" | wl-copy', "sh", e.id]);
    }

    function subtitle(e): string {
        return e.format !== "" ? e.imageInfo : "";
    }

    function mimeFor(format: string): string {
        switch (format) {
        case "jpeg":
        case "jpg":
            return "image/jpeg";
        case "gif":
            return "image/gif";
        case "tiff":
            return "image/tiff";
        case "bmp":
            return "image/bmp";
        default:
            return "image/png";
        }
    }

    // "[[ binary data 6 KiB png 96x96 ]]" -> { format: "png", info: "6 KiB · 96x96" }
    function imageMeta(preview: string): var {
        const m = /^\[\[\s*binary data\s+(.+?)\s+([A-Za-z0-9]+)\s+(\d+x\d+)\s*\]\]$/.exec(preview.trim());
        if (!m)
            return {
                format: "png",
                info: preview.trim()
            };
        return {
            format: m[2].toLowerCase(),
            info: `${m[1]} · ${m[3]}`
        };
    }

    function parse(text): void {
        let result = [];
        for (const line of text.split("\n")) {
            if (line === "")
                continue;
            // The preview itself never contains a tab (cliphist collapses
            // whitespace), so splitting on the first one is safe.
            const tab = line.indexOf("\t");
            if (tab <= 0)
                continue;
            const id = line.slice(0, tab);
            const preview = line.slice(tab + 1);
            const isImage = preview.startsWith("[[ binary data");
            const meta = isImage ? root.imageMeta(preview) : null;
            const title = isImage ? "Image" : preview.slice(0, root.matchLength);
            if (title.trim() === "")
                continue;
            result.push({
                key: "clip:" + id,
                id: id,
                text: title,
                // Image rows are searchable by what they are, not just "Image".
                lower: (isImage ? "image " + meta.info : title).toLowerCase(),
                mime: isImage ? root.mimeFor(meta.format) : "",
                format: isImage ? meta.format : "",
                image: "",
                imageInfo: isImage ? meta.info : ""
            });
        }
        root.entries = result;
        root.revision++;
        root.decodeNext();
    }

    // --- Image previews ---

    // Decodes every image entry that has no preview file yet, one at a time.
    // Rows appear immediately and swap in their thumbnail as each decode lands.
    function decodeNext(): void {
        if (decodeProc.running)
            return;
        let pending = null;
        for (const e of root.entries) {
            if (e.format !== "" && e.image === "" && !e.failed) {
                pending = e;
                break;
            }
        }
        if (!pending)
            return;
        const file = `${root.decodeDir}/${pending.id}.${pending.format}`;
        decodeProc.targetKey = pending.key;
        decodeProc.targetFile = file;
        decodeProc.command = ["sh", "-c", 'mkdir -p "$3" && exec cliphist decode "$1" > "$2"', "sh", pending.id, file, root.decodeDir];
        decodeProc.running = true;
    }

    Process {
        id: decodeProc

        property string targetKey: ""
        property string targetFile: ""

        onExited: (exitCode, exitStatus) => {
            const copy = root.entries.slice();
            for (let i = 0; i < copy.length; i++) {
                if (copy[i].key !== decodeProc.targetKey)
                    continue;
                copy[i] = Object.assign({}, copy[i], exitCode === 0 ? {
                    image: decodeProc.targetFile
                } : {
                    failed: true
                });
                break;
            }
            root.entries = copy;
            root.revision++;
            // Out of this call stack: decodeProc.running is still true here.
            Qt.callLater(root.decodeNext);
        }
    }

    Process {
        id: listProc

        command: ["cliphist", "list"]

        stdout: StdioCollector {
            id: listOut
        }

        onExited: (exitCode, exitStatus) => {
            // A missing or empty history is not an error worth shouting about:
            // `cliphist list` fails until something has been stored.
            if (exitCode === 0)
                root.parse(listOut.text);
            else if (root.entries.length > 0) {
                root.entries = [];
                root.revision++;
            }
            if (root.queued) {
                root.queued = false;
                root.refresh();
            }
        }
    }
}
