pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import qs
import qs.modules.common
import qs.modules.common.functions

// Proton VPN over the official app's keyring session (scripts/accounts/protonvpn_ctl.py).
// Status reads spawn Python (~0.5s), so they only run while watched (quick panel open
// or a page calling acquire()) plus one debounced read per NetworkManager event.
Singleton {
    id: root

    readonly property bool enableService: Config.options.accounts?.proton?.vpn?.enable ?? true
    readonly property int pollInterval: Config.options.accounts?.proton?.vpn?.pollInterval ?? 60000
    readonly property string helperPath: FileUtils.trimFileProtocol(`${Directories.scriptPath}/accounts/protonvpn_ctl.py`)

    property bool installed: false
    property bool loggedIn: false
    property string state: "" // Disconnected | Connecting | Connected | Disconnecting | Error
    property string server: ""
    property string country: ""
    property string account: ""
    property bool busy: false
    property string lastError: ""

    property int watchers: 0
    readonly property bool watched: root.watchers > 0 || GlobalStates.sidebarRightOpen
    function acquire() { root.watchers += 1; }
    function release() { root.watchers = Math.max(0, root.watchers - 1); }

    readonly property bool available: root.enableService && root.installed && root.loggedIn
    readonly property bool connected: root.available && root.state === "Connected"
    readonly property bool transitioning: root.busy || root.state === "Connecting" || root.state === "Disconnecting"
    readonly property string materialSymbol: root.connected ? "vpn_lock" : "vpn_key_off"

    function lastJson(text) {
        try { return JSON.parse(String(text).trim().split("\n").pop()); } catch (e) { return null; }
    }

    function applyStatus(text) {
        const s = root.lastJson(text);
        root.loggedIn = s?.installed === true && s.logged_in === true && typeof s.state === "string" && s.state !== "";
        root.state = root.loggedIn ? s.state : "";
        root.server = root.loggedIn ? String(s.server ?? "") : "";
        root.country = root.loggedIn ? String(s.country ?? "") : "";
        root.account = root.loggedIn ? String(s.account ?? "") : "";
    }

    function refresh() {
        if (root.enableService && root.installed && !statusProc.running)
            statusProc.running = true;
    }

    function toggle() {
        if (root.connected || root.state === "Connecting") disconnect();
        else connect();
    }

    function connect() { root.run(["connect"]); }
    function disconnect() { root.run(["disconnect"]); }

    function run(args) {
        if (!root.available || root.busy) return;
        root.busy = true;
        root.lastError = "";
        cmdProc.command = ["python3", root.helperPath, ...args];
        cmdProc.running = true;
    }

    Process {
        id: presenceProc
        running: root.enableService
        command: ["python3", "-c", "import importlib.util, sys; sys.exit(0 if importlib.util.find_spec('proton.vpn.core.api') else 1)"]
        onExited: (code) => { root.installed = code === 0; }
    }

    Process {
        id: statusProc
        command: ["python3", root.helperPath, "status"]
        stdout: StdioCollector { id: statusOut }
        onExited: (code) => root.applyStatus(code === 0 ? statusOut.text : "")
    }

    Process {
        id: cmdProc
        stdout: StdioCollector { id: cmdOut }
        onExited: (code) => {
            root.busy = false;
            if (code !== 0) {
                const p = root.lastJson(cmdOut.text);
                root.lastError = p?.error
                    ?? (p?.state ? Translation.tr("Proton VPN command ended in state %1").arg(p.state)
                                 : Translation.tr("Proton VPN command failed"));
                Quickshell.execDetached(["notify-send", Translation.tr("Proton VPN"), root.lastError, "-a", "Shell"]);
            }
            root.refresh();
        }
    }

    Timer {
        interval: root.pollInterval
        running: root.enableService && root.installed && root.watched
        repeat: true
        triggeredOnStart: true
        onTriggered: root.refresh()
    }

    // Proton connections are NM profiles, so an NM event is the transition itself.
    Timer {
        id: nmDebounce
        interval: 2000
        repeat: false
        onTriggered: root.refresh()
    }
    Connections {
        target: Network
        function onMonitorEvent() { if (root.watched && root.installed) nmDebounce.restart(); }
    }
}
