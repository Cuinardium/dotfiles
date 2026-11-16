.pragma library

// `next`'s items, in `previous`'s order where they were already there: the
// survivors keep their relative order, then the new ones follow in `next`'s
// order. Items gone from `next` are dropped. The items themselves are always
// `next`'s, so fresh data (sizes...) still comes through.
//
// For lists a view is showing while they get re-read: a re-read that orders
// things differently (by mtime, say, while they were appended as they arrived)
// would otherwise move rows under the reader.
function merge(previous, next, keyOf) {
    const byKey = new Map(next.map(item => [keyOf(item), item]));
    const result = [];
    for (const item of previous) {
        const key = keyOf(item);
        if (byKey.has(key)) {
            result.push(byKey.get(key));
            byKey.delete(key);
        }
    }
    for (const item of next) {
        if (byKey.has(keyOf(item)))
            result.push(item);
    }
    return result;
}
