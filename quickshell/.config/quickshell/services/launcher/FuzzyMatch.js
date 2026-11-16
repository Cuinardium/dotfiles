.pragma library

// fzf-style fuzzy matcher: the query must appear in the text as a
// subsequence; among all ways it can, the best-scoring alignment wins.
// Matches at word starts and camelCase humps score more, runs of consecutive
// characters score more, and gaps cost a little, so "fx" ranks "Firefox"'s
// "F…x" below "FX Studio" and "vsc" finds "Visual Studio Code".

const SCORE_MATCH = 16;
const GAP_START = -3;
const GAP_EXTEND = -1;
const BONUS_FIRST = 10;       // text starts with the match
const BONUS_BOUNDARY = 8;     // after a space, dash, dot, slash...
const BONUS_CAMEL = 7;        // fooBar, foo2
const BONUS_CONSECUTIVE = 5;
const LEADING_PENALTY = 0.3;  // per char skipped before the first match
const LEADING_PENALTY_MAX = 10;
const NONE = -1e9;

const BOUNDARIES = " -_./\\:()[]{},+";

function isLower(c) { return c >= "a" && c <= "z"; }
function isUpper(c) { return c >= "A" && c <= "Z"; }
function isDigit(c) { return c >= "0" && c <= "9"; }

function bonusAt(text, j) {
    if (j === 0)
        return BONUS_FIRST;
    const prev = text[j - 1];
    const cur = text[j];
    if (BOUNDARIES.indexOf(prev) !== -1)
        return BONUS_BOUNDARY;
    if ((isLower(prev) && isUpper(cur)) || (!isDigit(prev) && isDigit(cur)))
        return BONUS_CAMEL;
    return 0;
}

// query: lowercase, no whitespace. text: original case (for camelCase
// bonuses). lower: text.toLowerCase(), precomputed by the caller since the
// same text is matched on every keystroke.
// Returns { score, indices } or null when the query isn't a subsequence.
function match(query, text, lower) {
    const n = query.length;
    const m = text.length;
    if (n === 0)
        return { score: 0, indices: [] };
    // toLowerCase can change the length for a few code points; bonuses would
    // then point at the wrong chars, so fall back to the lowercase text.
    if (lower.length !== m)
        text = lower;
    if (n > m)
        return null;

    let qi = 0;
    for (let j = 0; j < m && qi < n; j++)
        if (lower[j] === query[qi])
            qi++;
    if (qi < n)
        return null;

    const bonus = new Array(m);
    for (let j = 0; j < m; j++)
        bonus[j] = bonusAt(text, j);

    // prev[j]: best score with query[0..i-1] matched and query[i-1] at j.
    // from[i*m + j]: where query[i-1] sat on that best path (for highlights).
    let prev = new Float64Array(m).fill(NONE);
    const from = new Int32Array(n * m).fill(-1);
    for (let j = 0; j < m; j++)
        if (lower[j] === query[0])
            prev[j] = SCORE_MATCH + bonus[j]
                - Math.min(j, LEADING_PENALTY_MAX) * LEADING_PENALTY;

    for (let i = 1; i < n; i++) {
        const cur = new Float64Array(m).fill(NONE);
        // carry: best prev[k] for k <= j-2, minus the gap from k to j.
        let carry = NONE;
        let carryFrom = -1;
        for (let j = 1; j < m; j++) {
            carry += GAP_EXTEND;
            if (j >= 2 && prev[j - 2] + GAP_START >= carry) {
                carry = prev[j - 2] + GAP_START;
                carryFrom = j - 2;
            }
            if (lower[j] !== query[i])
                continue;
            let best = NONE;
            let bestFrom = -1;
            if (prev[j - 1] > NONE / 2) {
                best = prev[j - 1] + BONUS_CONSECUTIVE;
                bestFrom = j - 1;
            }
            if (carryFrom >= 0 && carry > best) {
                best = carry;
                bestFrom = carryFrom;
            }
            if (bestFrom < 0)
                continue;
            cur[j] = best + SCORE_MATCH + bonus[j];
            from[i * m + j] = bestFrom;
        }
        prev = cur;
    }

    let end = -1;
    let score = NONE;
    for (let j = 0; j < m; j++)
        if (prev[j] > score) {
            score = prev[j];
            end = j;
        }
    if (end < 0)
        return null;

    const indices = new Array(n);
    for (let i = n - 1, j = end; i >= 0; i--) {
        indices[i] = j;
        j = from[i * m + j];
    }
    return { score: score, indices: indices };
}

// Splits a query into lowercase terms; every term must match (fzf's AND).
function terms(query) {
    return query.toLowerCase().split(/\s+/).filter(t => t.length > 0);
}

function escape(s) {
    return s.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;");
}

// StyledText markup for `text` with the chars at `indices` bold and in
// `color`. Everything else is escaped, so app names can't inject markup.
function highlight(text, indices, color) {
    if (!indices || indices.length === 0)
        return escape(text);
    const hit = new Set(indices);
    let out = "";
    let open = false;
    for (let j = 0; j < text.length; j++) {
        const on = hit.has(j);
        if (on && !open)
            out += `<font color="${color}"><b>`;
        else if (!on && open)
            out += "</b></font>";
        open = on;
        out += escape(text[j]);
    }
    if (open)
        out += "</b></font>";
    return out;
}
