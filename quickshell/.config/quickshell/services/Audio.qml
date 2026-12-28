pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pipewire
import Quickshell.Wayland

import "../util/StreamState.js" as StreamState

Singleton {
    id: root

    property var activeSink: null
    readonly property var sinkAudio: activeSink ? activeSink.audio : null

    // Safe bindings that react to the tracker
    readonly property real volume: sinkAudio ? sinkAudio.volume : 0
    readonly property bool muted: sinkAudio ? sinkAudio.muted : false

    readonly property var defaultSource: Pipewire.defaultAudioSource
    readonly property var sourceAudio: defaultSource ? defaultSource.audio : null
    readonly property bool sourceMuted: sourceAudio ? sourceAudio.muted : false

    readonly property var sinks: Pipewire.nodes.values.filter(node => node.type === PwNodeType.AudioSink)
    readonly property var sources: Pipewire.nodes.values.filter(node => node.type === PwNodeType.AudioSource)

    readonly property var _outStreams: Pipewire.nodes.values.filter(node => node.type === PwNodeType.AudioOutStream)

    // Apps playing sound. Recording streams are left to the privacy indicator.
    // Filter streams (node.link-group: Asahi's speaker DSP) aren't apps.
    readonly property var programs: root._outStreams.filter(node => !node.properties?.["node.link-group"])

    // Apps with an open window that have played sound before but have no stream
    // now (browsers drop theirs when nothing plays). They look like nodes, with
    // the volume WirePlumber will give their next stream.
    readonly property var idlePrograms: idleVariants.instances

    readonly property string _stateHome: Quickshell.env("XDG_STATE_HOME") || `${Quickshell.env("HOME")}/.local/state`
    readonly property var _stored: StreamState.parse(streamState.text())
    // key -> { volume?, muted? } set while idle. WirePlumber can't be told, so
    // it is applied when the app's stream shows up.
    readonly property var _pending: JSON.parse(store.pending)

    // normalized window class or app name -> desktop entry (or null)
    readonly property var _openApps: {
        const apps = {};
        for (const toplevel of ToplevelManager.toplevels.values) {
            if (!toplevel.appId)
                continue;
            const entry = DesktopEntries.heuristicLookup(toplevel.appId);
            apps[StreamState.normalize(toplevel.appId)] = entry;
            if (entry?.name)
                apps[StreamState.normalize(entry.name)] = entry;
        }
        return apps;
    }

    readonly property var _idleKeys: {
        const live = root.programs.map(node => StreamState.keyOf(node.properties ?? {}));
        return Object.keys(root._stored).filter(key => !live.includes(key) && StreamState.normalize(root._stored[key].name) in root._openApps).sort();
    }

    FileView {
        id: streamState
        path: `${root._stateHome}/wireplumber/stream-properties`
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
    }

    PersistentProperties {
        id: store
        reloadableId: "audio"
        // A JSON string: a JS object can't cross into the reloaded engine.
        property string pending: "{}"
    }

    Variants {
        id: idleVariants
        model: root._idleKeys

        QtObject {
            id: idle

            required property string modelData

            readonly property bool idle: true
            readonly property string key: idle.modelData
            readonly property var _saved: root._stored[idle.key]
            readonly property string name: idle._saved?.name ?? ""
            readonly property var properties: ({
                    "application.name": idle.name,
                    "application.icon-name": root._openApps[StreamState.normalize(idle.name)]?.icon || undefined
                })
            readonly property var audio: ({
                    volume: root._pending[idle.key]?.volume ?? idle._saved?.volume ?? 1,
                    muted: root._pending[idle.key]?.muted ?? idle._saved?.muted ?? false
                })
        }
    }

    // Hands new streams what was set while their app was idle.
    Variants {
        model: root.programs

        QtObject {
            id: stream

            required property var modelData

            readonly property string key: StreamState.keyOf(stream.modelData?.properties ?? {})
            readonly property var pending: stream.modelData?.ready ? root._pending[stream.key] : undefined

            // WirePlumber restores the old volume around the same time, so set
            // it again once that has settled.
            readonly property Timer settle: Timer {
                interval: 200
                onTriggered: {
                    stream.apply();
                    root._setPending(stream.key, null);
                }
            }

            function apply(): void {
                const audio = stream.modelData?.audio;
                if (!audio || !stream.pending)
                    return;
                if (stream.pending.volume !== undefined)
                    audio.volume = stream.pending.volume;
                if (stream.pending.muted !== undefined)
                    audio.muted = stream.pending.muted;
            }

            onPendingChanged: {
                if (!stream.pending)
                    return;
                stream.apply();
                stream.settle.restart();
            }
        }
    }

    // Merges `change` into what an app gets on its next stream; null forgets it.
    function _setPending(key: string, change: var): void {
        const all = Object.assign({}, root._pending);
        if (change)
            all[key] = Object.assign({}, all[key], change);
        else
            delete all[key];
        store.pending = JSON.stringify(all);
    }

    function refreshDefaultSink() {
        activeSink = Pipewire.defaultAudioSink ?? null;
    }

    // Volume and mute are only live on bound nodes.
    PwObjectTracker {
        id: sinkTracker
        objects: [root.activeSink, root.defaultSource].filter(node => node)
    }

    PwObjectTracker {
        id: programsTracker
        objects: root._outStreams
    }

    Connections {
        target: Pipewire

        function onDefaultAudioSinkChanged() {
            root.refreshDefaultSink();
        }
    }

    Component.onCompleted: {
        root.refreshDefaultSink();
        Qt.callLater(root.refreshDefaultSink);
    }

    function deviceName(node): string {
        return node?.description || node?.nickname || node?.name || qsTr("Unknown");
    }

    // Properties (application.name, ...) are only populated for bound nodes.
    function programName(node): string {
        const p = node?.properties ?? {};
        return p["application.name"] ?? p["application.process.binary"] ?? node?.name ?? "";
    }

    function programIcon(node): string {
        const p = node?.properties ?? {};
        return p["application.icon-name"] ?? DesktopEntries.heuristicLookup(root.programName(node))?.icon ?? "";
    }

    function setDefaultSink(node): void {
        Pipewire.preferredDefaultAudioSink = node;
    }

    function setDefaultSource(node): void {
        Pipewire.preferredDefaultAudioSource = node;
    }

    function toggleMute() {
        if (sinkAudio) {
            sinkAudio.muted = !sinkAudio.muted;
        }
    }

    function toggleSourceMute(): void {
        if (sourceAudio)
            sourceAudio.muted = !sourceAudio.muted;
    }

    function adjustVolume(delta) {
        if (sinkAudio) {
            let newVol = sinkAudio.volume + delta;
            sinkAudio.volume = Math.max(0, Math.min(newVol, 1.0));
        }
    }

    function toggleProgramMute(node): void {
        if (node?.idle)
            root._setPending(node.key, { muted: !node.audio.muted });
        else if (node?.audio)
            node.audio.muted = !node.audio.muted;
    }

    function setProgramVolume(node, volume: real): void {
        const clamped = Math.max(0, Math.min(volume, 1.0));
        if (node?.idle)
            root._setPending(node.key, { volume: clamped });
        else if (node?.audio)
            node.audio.volume = clamped;
    }
}
