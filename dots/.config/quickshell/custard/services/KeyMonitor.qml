pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import qs
import qs.modules.common

// Physical key state from scripts/keyboard/key_monitor.py (evdev keycodes,
// never characters; nothing reaches disk). Runs only while the OSK is open
// (physical-key highlight) or keycast is enabled — a reader of every key is
// a keylogger unless its lifetime is an explicit user gesture. Needs `input`
// group membership; without it consumers degrade silently. No respawn on
// crash: reopening the OSK (or toggling keycast) is the retry. Consumers
// must read `pressed[code] === true` in bindings: a helper call loses the
// property dependency and never redraws.
Singleton {
    id: root

    readonly property bool watching: !GlobalStates.screenLocked && (
        (GlobalStates.oskOpen && (Config.options.osk?.showPhysicalKeys ?? true))
        || (Config.options.osk?.keycastEnable ?? false))

    // Keycodes currently down, as a map. Reassigned (copy-on-write) on change:
    // `property var` only notifies on reassignment.
    property var pressed: ({})

    // Fired on each key-down with the full down-set at that moment (keycast).
    signal keyDown(int code)

    // Bound, not change-driven: the singleton instantiates lazily when the
    // first consumer appears, which is usually *after* watching flipped
    // true (toggle clicked, then Keycast loads and references us) - an
    // onWatchingChanged handler would never fire for that initial true.
    // Stopping clears pressed via onExited below.
    Process {
        id: monitor
        running: root.watching
        command: ["python3", `${Directories.scriptPath}/keyboard/key_monitor.py`]
        onExited: root.pressed = ({})
        stdout: SplitParser {
            onRead: line => {
                if (!root.watching) return;
                let parsed = null;
                try { parsed = JSON.parse(line.trim()); } catch (e) { return; }
                if (parsed.state === "watching") return;
                if (parsed.state === "unavailable" || typeof parsed.code !== "number") return;
                const next = Object.assign({}, root.pressed);
                if (parsed.down === 1) {
                    // Dedup: with a remapper's virtual device mirroring the
                    // physical one, the same press arrives twice.
                    const wasDown = next[parsed.code] === true;
                    next[parsed.code] = true;
                    root.pressed = next;
                    if (!wasDown) root.keyDown(parsed.code);
                } else {
                    delete next[parsed.code];
                    root.pressed = next;
                }
            }
        }
    }
}
