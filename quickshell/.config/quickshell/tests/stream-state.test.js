import { describe, expect, test } from "bun:test";
import { load } from "./load.js";

const { parse, keyOf, normalize } = load("util/StreamState.js", ["parse", "keyOf", "normalize"]);

describe("StreamState.parse", () => {
    test("reads playback apps on the slider's cubic scale", () => {
        const apps = parse([
            "[stream-properties]",
            'Input/Audio:application.name:Firefox={"mute":false}',
            'Output/Audio:media.role:Music={"mute":false}',
            'Output/Audio:application.name:Teams\\sfor\\sLinux={"channelVolumes":[0.125, 0.125], "mute":true}',
            'Output/Audio:application.id:mpv={"channelVolumes":[]}',
            "Output/Audio:application.name:broken={",
        ].join("\n"));
        expect(apps).toEqual({
            "application.name:Teams for Linux": { name: "Teams for Linux", volume: 0.5, muted: true },
            "application.id:mpv": { name: "mpv", volume: 1, muted: false },
        });
    });

    test("unescapes keys", () => {
        expect(Object.keys(parse("Output/Audio:application.name:a\\s\\ob\\c\\e\\\\={}"))).toEqual(["application.name:a [b]=\\"]);
    });
});

test("keyOf prefers the application id, like WirePlumber", () => {
    expect(keyOf({ "application.id": "mpv", "application.name": "mpv Media Player" })).toBe("application.id:mpv");
    expect(keyOf({ "application.name": "Firefox" })).toBe("application.name:Firefox");
});

test("normalize matches app names to window classes", () => {
    expect(normalize("Teams for Linux")).toBe(normalize("teams-for-linux"));
});
