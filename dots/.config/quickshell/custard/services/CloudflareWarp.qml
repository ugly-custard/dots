pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import qs
import qs.modules.common

Singleton {
    id: root

    // `connected` is only set from a probed status, never optimistically, so
    // a down daemon cannot read as connected.
    property bool installed: false
    property bool daemonUp: false
    property bool connected: false
    property bool busy: cmdProc.running
    readonly property bool available: root.installed && root.daemonUp

    function refresh() {
        if (statusProc.running) return;
        statusProc.running = true;
    }

    function toggle() {
        if (!root.available || root.busy) return;
        cmdProc.command = ["warp-cli", root.connected ? "disconnect" : "connect"];
        cmdProc.running = true;
    }

    function disconnect() {
        if (!root.available || root.busy || !root.connected) return;
        cmdProc.command = ["warp-cli", "disconnect"];
        cmdProc.running = true;
    }

    function notify(message) {
        Quickshell.execDetached(["notify-send", Translation.tr("Cloudflare WARP"), message, "-a", "Shell"]);
    }

    Process {
        id: whichProc
        running: true
        command: ["sh", "-c", "command -v warp-cli"]
        onExited: (code) => {
            root.installed = code === 0;
            if (root.installed) root.refresh();
        }
    }

    Process {
        id: statusProc
        command: ["warp-cli", "status"]
        stdout: StdioCollector { id: statusOut }
        onExited: (code) => {
            const text = statusOut.text;
            root.daemonUp = code === 0 && !text.includes("Unable to connect");
            root.connected = root.daemonUp && text.includes("Connected");
        }
    }

    Process {
        id: cmdProc
        stderr: StdioCollector { id: cmdErr }
        onExited: (code) => {
            if (code !== 0) root.notify(cmdErr.text.trim() || Translation.tr("WARP command failed"));
            root.refresh();
        }
    }

    Timer {
        running: root.installed && GlobalStates.sidebarRightOpen
        interval: 15000
        repeat: true
        triggeredOnStart: true
        onTriggered: root.refresh()
    }
}
