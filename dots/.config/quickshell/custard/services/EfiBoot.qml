pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.modules.common
import qs

// Reboot into a chosen firmware boot entry: set BootNext via pkexec, then reboot.
// Works regardless of bootloader (GRUB, systemd-boot, Windows Boot Manager).
Singleton {
    id: root

    // [{ num: "0000", label: "Windows Boot Manager", current: bool }]
    property var entries: []
    property string pendingNum: ""
    property string pendingLabel: ""

    // Pure parser (unit-tested). Drops inactive entries and transient media
    // ("UEFI:USB...", BBS fallbacks); "UEFI OS" survives. BootOrder = display order.
    function parseEntries(text) {
        let current = ""
        let order = []
        const found = []
        for (const line of text.split("\n")) {
            let m;
            if ((m = line.match(/^BootCurrent:\s*([0-9A-Fa-f]{4})/))) current = m[1];
            else if ((m = line.match(/^BootOrder:\s*(.*)/))) order = m[1].split(",").map(s => s.trim());
            else if ((m = line.match(/^Boot([0-9A-Fa-f]{4})(\*?)\s+(.*)$/)) && m[2] === "*") {
                // Label ends at the tab-separated device path (sometimes glued on).
                const label = m[3].split("\t")[0].replace(/(HD\(|PciRoot\(|BBS\(|VenMsg\(|Fv\().*$/, "").trim();
                if (label && !label.startsWith("UEFI:"))
                    found.push({ num: m[1], label, current: m[1] === current });
            }
        }
        const rank = num => { const i = order.indexOf(num); return i < 0 ? 9999 : i; };
        return found.sort((a, b) => rank(a.num) - rank(b.num));
    }

    function refresh() {
        if (!listProc.running) listProc.running = true;
    }

    function rebootInto(num, label) {
        root.pendingNum = num;
        root.pendingLabel = label;
        setNextProc.running = true;
    }

    function notify(title, body) {
        Quickshell.execDetached(["notify-send", title, body, "-a", "Session"]);
    }

    Process {
        id: listProc
        command: ["efibootmgr"]
        stdout: StdioCollector {
            id: listCollector
            onStreamFinished: root.entries = root.parseEntries(listCollector.text)
        }
        onExited: (code) => { if (code !== 0) root.entries = []; } // non-EFI / no efibootmgr
    }

    Process {
        id: setNextProc
        command: ["pkexec", "efibootmgr", "-n", root.pendingNum]
        onExited: (code) => {
            if (code === 0) rebootProc.running = true;
            // 126/127 = polkit dismissal/failure: the user's call, stay quiet.
            else if (code !== 126 && code !== 127)
                root.notify("Reboot cancelled", `efibootmgr failed to set BootNext (${code})`);
        }
    }

    // A Process, not Session.reboot(): execDetached reports no exit code, and
    // a silently-failed reboot would strand the machine with BootNext armed.
    Process {
        id: rebootProc
        command: ["bash", "-c", "reboot || loginctl reboot"]
        onExited: (code) => { if (code !== 0) disarmProc.running = true; }
    }

    // Reboot failed with BootNext armed: clear it (second polkit prompt, unavoidable).
    Process {
        id: disarmProc
        command: ["pkexec", "efibootmgr", "-N"]
        onExited: (code) => {
            if (code === 0)
                root.notify("Reboot failed", `Could not reboot into ${root.pendingLabel}. BootNext was cleared, so this machine still boots as usual.`);
            else
                root.notify("Reboot failed - BootNext still set",
                    `Could not reboot into ${root.pendingLabel}, and clearing BootNext failed (${code}). The next restart will boot ${root.pendingLabel}. Run: sudo efibootmgr -N`);
        }
    }
}
