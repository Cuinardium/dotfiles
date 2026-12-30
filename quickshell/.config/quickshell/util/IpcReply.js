.pragma library

// What `qs ipc` functions that can fail answer with: one JSON object, always
// with `ok`. (`qs ipc call` itself exits 0 whatever happens.)

function ok(extra) {
    return JSON.stringify(Object.assign({ ok: true }, extra ?? {}));
}

function fail(error, extra) {
    return JSON.stringify(Object.assign({ ok: false, error: error }, extra ?? {}));
}

// "on" | "off" | "toggle" -> the wanted bool, or null for anything else.
function wanted(state, current) {
    switch (state) {
    case "on":
        return true;
    case "off":
        return false;
    case "toggle":
        return !current;
    default:
        return null;
    }
}

const BAD_STATE = "expected on | off | toggle";

// The one item called `name`: by id first, then by name, ignoring case.
// {item} or {error}.
function pick(items, name, idOf, nameOf) {
    const byId = items.find(i => String(idOf(i)) === name);
    if (byId)
        return { item: byId };
    const wantedName = name.toLowerCase();
    const hits = items.filter(i => String(nameOf(i)).toLowerCase() === wantedName);
    if (hits.length === 1)
        return { item: hits[0] };
    return { error: hits.length === 0 ? `"${name}" not found` : `"${name}" matches ${hits.length}, use an id` };
}
