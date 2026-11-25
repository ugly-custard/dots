pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick

/**
 * Exposes Caps Lock and Num Lock state.
 * No Hyprland IPC event carries lock-key state, so it is read from the
 * keyboard's LEDs under /sys/class/leds (the kernel keeps them in sync with
 * the seat's xkb state) by one long-lived bash loop of builtins only, which
 * prints a line when either value changes. A `hyprctl devices -j` poll is the
 * fallback for a keyboard with no LED nodes.
 * `ready` stays false until the first read so the startup state is not
 * mistaken for a toggle.
 */
Singleton {
    id: root

    property bool capsLockOn: false
    property bool numLockOn: false
    property bool ready: false
    property bool useFallback: false

    Process {
        id: ledWatcher
        running: !root.useFallback
        // `read -t` on a self-held pipe instead of `sleep`, which would fork
        // /usr/bin/sleep every tick. setpriv: Quickshell doesn't reap children
        // when it's killed, so without it each restart orphaned another loop.
        command: ["setpriv", "--pdeathsig", "TERM", "--", "bash", "-c",
            'shopt -s nullglob; caps=(/sys/class/leds/*::capslock/brightness); ' +
            'num=(/sys/class/leds/*::numlock/brightness); ' +
            '[ ${#caps[@]} -gt 0 ] && [ ${#num[@]} -gt 0 ] || exit 1; ' +
            'CAPS=${caps[0]}; NUM=${num[0]}; ' +
            'exec 3<> <(:); last=""; while :; do ' +
            'read c < "$CAPS" 2>/dev/null || exit 1; ' +
            'read n < "$NUM" 2>/dev/null || exit 1; ' +
            'cur="$c $n"; if [ "$cur" != "$last" ]; then echo "$cur"; last="$cur"; fi; ' +
            'read -t 0.3 -u 3 || :; done']
        stdout: SplitParser {
            onRead: line => {
                const parts = line.trim().split(" ");
                if (parts.length !== 2)
                    return;
                root.capsLockOn = parts[0] !== "0";
                root.numLockOn = parts[1] !== "0";
                root.ready = true;
            }
        }
        // No LED nodes, or the keyboard was unplugged: respawning would only
        // exit again.
        onExited: (exitCode, exitStatus) => root.useFallback = true
    }

    Process {
        id: devicesProc
        command: ["hyprctl", "devices", "-j"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const data = JSON.parse(this.text);
                    if (!data.keyboards || data.keyboards.length === 0)
                        return;
                    const keyboard = data.keyboards.find(k => k.main === true) ?? data.keyboards[0];
                    root.capsLockOn = keyboard.capsLock;
                    root.numLockOn = keyboard.numLock;
                    root.ready = true;
                } catch (e) {
                    console.log("[KeyboardLocks] Parse error:", e);
                }
            }
        }
    }

    Timer {
        interval: 300
        running: root.useFallback
        repeat: true
        triggeredOnStart: true
        onTriggered: devicesProc.running = true
    }
}
