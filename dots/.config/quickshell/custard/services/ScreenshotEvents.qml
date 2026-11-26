pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

/**
 * Central "a screenshot was taken" event source. Hyprland keybinds reach it
 * over IPC:
 *   qs -c custard ipc call screenshot notify /path/to/shot.png
 * notify() validates before emitting: the file must exist and look like an
 * image. Validation is sanity (IPC is same-user), not a security boundary -
 * but consumers must still never splice the path into a shell string.
 */
Singleton {
    id: root

    signal screenshotTaken(string path)

    function emitIfValid(path) {
        const p = (path ?? "").trim();
        if (!p.startsWith("/")) {
            console.warn("[ScreenshotEvents] ignoring non-absolute path:", p);
            return;
        }
        if (!/\.(png|jpe?g|webp)$/i.test(p)) {
            console.warn("[ScreenshotEvents] ignoring non-image path:", p);
            return;
        }
        root.probeQueue.push(p);
        root.probeNext();
    }

    // One probe at a time, queued: a second notify() while one runs would
    // otherwise overwrite its path and the first screenshot would be lost.
    property var probeQueue: []
    function probeNext() {
        if (existenceProbe.running || root.probeQueue.length === 0) return;
        existenceProbe.exec(["test", "-f", root.probeQueue[0]]);
    }

    // `test -f` with the path as an argument (never interpolated).
    Process {
        id: existenceProbe
        onExited: (exitCode, exitStatus) => {
            const p = root.probeQueue.shift();
            if (exitCode === 0)
                root.screenshotTaken(p);
            else
                console.warn("[ScreenshotEvents] ignoring missing file:", p);
            root.probeNext();
        }
    }

    IpcHandler {
        target: "screenshot"
        function notify(path: string): void {
            root.emitIfValid(path);
        }
    }
}
