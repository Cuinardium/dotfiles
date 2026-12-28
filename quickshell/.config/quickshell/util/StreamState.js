.pragma library

// WirePlumber's stream-properties state file: the volume every app last played
// at, one "Output/Audio:application.name:Firefox={json}" per line. Spaces,
// brackets and equal signs in the key are escaped.

const ESCAPES = { s: " ", e: "=", o: "[", c: "]", "\\": "\\" };

const PREFIX = "Output/Audio:";

function unescapeKey(key) {
    return key.replace(/\\(.)/g, (whole, c) => ESCAPES[c] ?? whole);
}

// "application.name:Firefox" -> { name, volume, muted } for every app that has
// played sound. The volume is on the cubic scale the sliders use.
function parse(text) {
    const apps = {};
    for (const line of text.split("\n")) {
        const split = line.indexOf("=");
        if (split < 0 || !line.startsWith(PREFIX))
            continue;
        const key = unescapeKey(line.slice(PREFIX.length, split));
        const app = key.match(/^application\.(?:id|name):(.+)$/);
        if (!app)
            continue;
        let props;
        try {
            props = JSON.parse(line.slice(split + 1));
        } catch (e) {
            continue;
        }
        const channels = props.channelVolumes ?? [];
        const volume = channels.length > 0 ? channels.reduce((sum, v) => sum + Math.cbrt(v), 0) / channels.length : 1;
        apps[key] = { name: app[1], volume, muted: props.mute ?? false };
    }
    return apps;
}

// The key WirePlumber files a stream under.
function keyOf(props) {
    if (props["application.id"])
        return "application.id:" + props["application.id"];
    return "application.name:" + (props["application.name"] ?? "");
}

// "Teams for Linux" and "teams-for-linux" are the same app. (No \p{L} here:
// QML's engine doesn't know unicode classes.)
function normalize(name) {
    return name.toLowerCase().replace(/[\s._-]+/g, "");
}
