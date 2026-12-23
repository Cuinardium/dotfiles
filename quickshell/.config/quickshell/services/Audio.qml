pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Services.Pipewire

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
        if (node?.audio)
            node.audio.muted = !node.audio.muted;
    }

    function setProgramVolume(node, volume: real): void {
        if (node?.audio)
            node.audio.volume = Math.max(0, Math.min(volume, 1.0));
    }
}
