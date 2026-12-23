pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Services.Pipewire

/**
 * Who is using the microphone, the camera or the screen, read from Pipewire.
 *
 *  - mic:    an app stream recording audio ("Stream/Input/Audio"). Streams that
 *            record a sink monitor (visualizers, desktop-audio capture) and the
 *            "/Internal" bluetooth loopbacks are not microphone use. Neither
 *            are filter streams (node.link-group: Asahi's mic DSP, always
 *            present): an app recording through one has its own stream.
 *  - camera: a camera source (v4l2/libcamera, media.role Camera) with a link to
 *            some consumer. Apps that open /dev/video* directly bypass Pipewire
 *            and are not seen.
 *  - screen: a non-camera video source exists. xdg-desktop-portal-hyprland only
 *            creates one ("xdph-streaming-*") while a screencast is running.
 */
Singleton {
    id: root

    readonly property var _nodes: Pipewire.nodes.values

    // Node properties (media.class, ...) are only populated for bound nodes.
    PwObjectTracker {
        objects: root._nodes
    }

    function _props(node): var {
        return node?.properties ?? {};
    }

    function _mediaClass(node): string {
        return root._props(node)["media.class"] ?? "";
    }

    function _appName(node): string {
        const p = root._props(node);
        return p["application.name"] ?? p["application.process.binary"] ?? node?.name ?? "";
    }

    function _isCamera(node): bool {
        if (root._mediaClass(node) !== "Video/Source")
            return false;
        const name = node?.name ?? "";
        return root._props(node)["media.role"] === "Camera" || name.startsWith("v4l2_") || name.startsWith("libcamera");
    }

    readonly property var micStreams: root._nodes.filter(n => root._mediaClass(n) === "Stream/Input/Audio" && root._props(n)["stream.capture.sink"] !== "true" && !root._props(n)["node.link-group"])

    readonly property var cameraUsers: Pipewire.linkGroups.values.filter(g => root._isCamera(g.source)).map(g => g.target)

    readonly property var screenSources: root._nodes.filter(n => root._mediaClass(n) === "Video/Source" && !root._isCamera(n))

    readonly property bool micActive: root.micStreams.length > 0
    readonly property bool cameraActive: root.cameraUsers.length > 0
    readonly property bool screenActive: root.screenSources.length > 0
    readonly property bool anyActive: root.micActive || root.cameraActive || root.screenActive

    // Deduplicated app names, for future popovers/tooltips.
    readonly property var micApps: [...new Set(root.micStreams.map(n => root._appName(n)))]
    readonly property var cameraApps: [...new Set(root.cameraUsers.map(n => root._appName(n)))]
}
