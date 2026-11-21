pragma Singleton
pragma ComponentBehavior: Bound

import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import QtQuick

/**
 * Who else is screencasting, for the record indicator's count badge.
 *
 * ImI's MediaCapture also watches the mic and camera for its privacy
 * indicator. custard has no privacy indicator, so only the screencast half is
 * kept: the other half spawned pactl and fuser every two seconds for nothing.
 */
Singleton {
    id: root

    // Screen sharing/recording via xdg-desktop-portal. Hyprland fires a
    // `screencast` event with "STATE,OWNER" (STATE 1 = a cast is active, 0 =
    // none). Event-driven, so a cast already running before the shell started
    // isn't reflected until it next toggles.
    property bool screencastActive: false
    // Who holds the cast, where that can be known at all. Portal casts -
    // Discord and browser shares, OBS's pipewire capture - are PipeWire
    // video consumers and carry their app identity; wlr-screencopy and kms
    // captures (grim, gpu-screen-recorder) never touch PipeWire and cannot
    // be named by anyone, so an empty list here means "active but
    // anonymous", not "nothing".
    property var screencastApps: []

    // Electron/WebRTC apps all report a generic application.name ("Chromium",
    // "WEBRTC VoiceEngine"); the process binary carries the real identity
    // (e.g. Vesktop). Verified live: Vesktop's stream is
    // application.name="Chromium", application.process.binary="vesktop".
    readonly property var genericAppNames: ["chromium", "chromium input", "electron", "webrtc voiceengine", "chrome input"]
    function resolveAppName(name: var, binary: var): var {
        if (binary && (!name || root.genericAppNames.indexOf(name.toLowerCase()) !== -1))
            return binary.charAt(0).toUpperCase() + binary.slice(1);
        return name;
    }

    // The PipeWire video graph, reduced to who is reading a screen cast. A
    // RUNNING Stream/Input/Video node is a video consumer; the link table says
    // what it reads. A consumer whose source is a v4l2 node is watching a
    // camera, not a cast, and is left out.
    function parseScreencastConsumers(raw: var): var {
        let arr;
        try {
            arr = JSON.parse(raw);
        } catch (e) {
            return [];
        }
        if (!Array.isArray(arr)) return [];
        const nodes = {};
        const sourceOf = {};
        for (const item of arr) {
            if (!item) continue;
            if (item.type === "PipeWire:Interface:Node") {
                const props = item.info?.props ?? {};
                nodes[item.id] = {
                    mediaClass: props["media.class"] ?? "",
                    api: props["device.api"] ?? "",
                    state: item.info?.state ?? "",
                    name: root.resolveAppName(
                        props["application.name"] ?? props["node.name"],
                        props["application.process.binary"]),
                };
            } else if (item.type === "PipeWire:Interface:Link") {
                const output = item.info?.["output-node-id"];
                const input = item.info?.["input-node-id"];
                if (output !== undefined && input !== undefined)
                    sourceOf[input] = output;
            }
        }
        const screen = [];
        for (const id in nodes) {
            const node = nodes[id];
            if (node.mediaClass !== "Stream/Input/Video") continue;
            if (node.state !== "running") continue;
            if (!node.name) continue;
            const source = nodes[sourceOf[id]];
            if (source && source.api === "v4l2") continue;
            if (screen.indexOf(node.name) === -1) screen.push(node.name);
        }
        return screen;
    }

    function refreshScreencast(): void {
        if (!root.screencastActive) return;
        if (!pwDumpProc.running) pwDumpProc.running = true;
    }

    onScreencastActiveChanged: {
        if (root.screencastActive) root.refreshScreencast();
        else root.screencastApps = [];
    }

    Connections {
        target: Hyprland
        function onRawEvent(event) {
            if (event.name !== "screencast") return;
            root.screencastActive = String(event.data ?? "").split(",")[0].trim() === "1";
        }
    }

    // Apps join and leave a cast without a new screencast event.
    Timer {
        interval: 2000
        running: root.screencastActive
        repeat: true
        onTriggered: root.refreshScreencast()
    }

    Process {
        id: pwDumpProc
        environment: ({ LANG: "C", LC_ALL: "C" })
        command: ["pw-dump"]
        stdout: StdioCollector {
            onStreamFinished: {
                root.screencastApps = root.parseScreencastConsumers(text);
            }
        }
        onExited: (exitCode, exitStatus) => {
            // pw-dump missing or failing keeps the generic line - graceful.
            if (exitCode !== 0) root.screencastApps = [];
        }
    }
}
