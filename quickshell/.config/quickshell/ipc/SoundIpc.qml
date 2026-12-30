import Quickshell
import Quickshell.Io
import Quickshell.Services.Mpris
import qs.services

import "../util/IpcReply.js" as Reply

// Volumes, audio devices and media players.
Scope {
    id: root

    function device(node: var, current: var): var {
        return { id: node.id, name: Audio.deviceName(node), current: node === current };
    }

    readonly property var programs: Audio.programs.concat(Audio.idlePrograms)

    function programId(node: var): string {
        return node.idle ? node.key : String(node.id);
    }

    function program(name: string): var {
        return Reply.pick(root.programs, name, root.programId, Audio.programName);
    }

    IpcHandler {
        target: "audio"

        // JSON {"output": {volume, muted, devices}, "input": {...}, "programs": [{id, name, volume, muted, idle}]}
        function state(): string {
            return JSON.stringify({
                output: {
                    volume: Audio.volume, muted: Audio.muted,
                    devices: Audio.sinks.map(n => root.device(n, Audio.activeSink))
                },
                input: {
                    volume: Audio.sourceAudio?.volume ?? 0, muted: Audio.sourceMuted,
                    devices: Audio.sources.map(n => root.device(n, Audio.defaultSource))
                },
                programs: root.programs.map(n => ({
                    id: root.programId(n), name: Audio.programName(n),
                    volume: n.audio?.volume ?? 0, muted: n.audio?.muted ?? false, idle: n.idle ?? false
                }))
            });
        }
        // volume: 0..1
        function setVolume(volume: real): string {
            if (!Audio.sinkAudio)
                return Reply.fail("no output device");
            Audio.adjustVolume(volume - Audio.volume);
            return Reply.ok({ volume: Audio.volume });
        }
        // state: "on" | "off" | "toggle", here and below.
        function mute(state: string): string {
            const wanted = Reply.wanted(state, Audio.muted);
            if (wanted === null)
                return Reply.fail(Reply.BAD_STATE);
            if (!Audio.sinkAudio)
                return Reply.fail("no output device");
            if (wanted !== Audio.muted)
                Audio.toggleMute();
            return Reply.ok({ muted: wanted });
        }
        function muteInput(state: string): string {
            const wanted = Reply.wanted(state, Audio.sourceMuted);
            if (wanted === null)
                return Reply.fail(Reply.BAD_STATE);
            if (!Audio.sourceAudio)
                return Reply.fail("no input device");
            if (wanted !== Audio.sourceMuted)
                Audio.toggleSourceMute();
            return Reply.ok({ muted: wanted });
        }
        // device: an id or name from `state`.
        function setOutput(device: string): string {
            const found = Reply.pick(Audio.sinks, device, n => n.id, Audio.deviceName);
            if (found.error)
                return Reply.fail(found.error);
            Audio.setDefaultSink(found.item);
            return Reply.ok();
        }
        function setInput(device: string): string {
            const found = Reply.pick(Audio.sources, device, n => n.id, Audio.deviceName);
            if (found.error)
                return Reply.fail(found.error);
            Audio.setDefaultSource(found.item);
            return Reply.ok();
        }
        // program: an id or name from `state`.
        function setProgramVolume(program: string, volume: real): string {
            const found = root.program(program);
            if (found.error)
                return Reply.fail(found.error);
            Audio.setProgramVolume(found.item, volume);
            return Reply.ok();
        }
        function muteProgram(program: string, state: string): string {
            const found = root.program(program);
            if (found.error)
                return Reply.fail(found.error);
            const muted = found.item.audio?.muted ?? false;
            const wanted = Reply.wanted(state, muted);
            if (wanted === null)
                return Reply.fail(Reply.BAD_STATE);
            if (wanted !== muted)
                Audio.toggleProgramMute(found.item);
            return Reply.ok({ muted: wanted });
        }
    }

    // "" is the player that is playing, else the first one.
    function player(name: string): var {
        const players = Mpris.players.values;
        if (name !== "")
            return Reply.pick(players, name, p => p.dbusName, p => p.identity);
        const item = players.find(p => p.isPlaying) ?? players[0];
        return item ? { item: item } : { error: "no media player" };
    }

    IpcHandler {
        target: "media"

        // JSON [{id, name, title, artist, playing, position, length, canSeek, canToggle}] (seconds)
        function list(): string {
            return JSON.stringify(Mpris.players.values.map(p => ({
                id: p.dbusName, name: p.identity, title: p.trackTitle, artist: p.trackArtist,
                playing: p.isPlaying, position: p.position, length: p.length,
                canSeek: p.canSeek, canToggle: p.canTogglePlaying
            })));
        }
        // player: an id or name from `list`, "" for the one playing.
        function toggle(player: string): string {
            const found = root.player(player);
            if (found.error)
                return Reply.fail(found.error);
            if (!found.item.canTogglePlaying)
                return Reply.fail("this player can't be paused");
            found.item.togglePlaying();
            return Reply.ok();
        }
        // seconds: relative, negative goes back.
        function seek(player: string, seconds: real): string {
            const found = root.player(player);
            if (found.error)
                return Reply.fail(found.error);
            if (!found.item.canSeek)
                return Reply.fail("this player can't seek");
            found.item.seek(seconds);
            return Reply.ok();
        }
    }
}
