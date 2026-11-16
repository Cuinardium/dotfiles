.pragma library

// Brings a ListModel in line with a list of items in place, matched by key:
// rows whose key went away are removed, the rest are moved into order and new
// ones inserted. Rows that survive keep their delegates (decoded images, state,
// scroll), which replacing the model wholesale would rebuild.
//
//   model    anything with count, get(i), remove(i), move(from, to, n),
//            insert(i, row): a ListModel, or a fake in tests
//   items    the list the model should end up mirroring
//   keyOf    item → key
//   rowKey   model row (from get) → key
//   rowOf    item → the row to insert
//   update   optional (i, item): for a row that was already there, to touch
//            what changed in place
//
// Returns how many rows were inserted.
function sync(model, items, keyOf, rowKey, rowOf, update) {
    const wanted = items.map(keyOf);
    const keep = new Set(wanted);

    // The model's keys, kept alongside it so nothing is read back twice.
    const keys = [];
    for (let i = 0; i < model.count; i++)
        keys.push(rowKey(model.get(i)));

    for (let i = keys.length - 1; i >= 0; i--) {
        if (!keep.has(keys[i])) {
            model.remove(i);
            keys.splice(i, 1);
        }
    }

    let inserted = 0;
    for (let i = 0; i < wanted.length; i++) {
        if (keys[i] !== wanted[i]) {
            const from = keys.indexOf(wanted[i], i + 1);
            if (from < 0) {
                model.insert(i, rowOf(items[i]));
                keys.splice(i, 0, wanted[i]);
                inserted++;
                continue;
            }
            model.move(from, i, 1);
            keys.splice(from, 1);
            keys.splice(i, 0, wanted[i]);
        }
        if (update)
            update(i, items[i]);
    }
    return inserted;
}
