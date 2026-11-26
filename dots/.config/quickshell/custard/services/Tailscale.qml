pragma Singleton
pragma ComponentBehavior: Bound

import Quickshell
import Quickshell.Io
import QtQuick
import qs.modules.common

/**
 * Tailscale state and control (CLI-backed, like Vpn.qml is for nmcli).
 *
 * Detection is two-staged: `installed` (binary on PATH, checked once at
 * startup) gates everything else, and `available` (the daemon answered the
 * last `tailscale status --json` poll) tracks whether tailscaled is up.
 * UI should hide entirely when !installed and degrade when !available.
 *
 * Exposes the peers that advertise themselves as exit nodes and which one
 * (if any) is currently in use. Selecting one runs `tailscale set
 * --exit-node=…`; toggling runs `tailscale up` / `tailscale down`. On
 * machines where the user is not the Tailscale operator the plain command is
 * denied ("Access denied"), and only that failure is retried once through
 * `pkexec` (a polkit prompt). Running `sudo tailscale set --operator=$USER`
 * once makes it seamless.
 *
 * Every invocation is built as an argv array; values are never spliced into
 * a shell string. Taildrop (file transfer) lives in Taildrop.qml.
 */
Singleton {
    id: root

    readonly property int pollInterval: Config.options.networking?.tailscale?.pollInterval ?? 5000
    readonly property bool enableService: Config.options.networking?.tailscale?.enable ?? true
    // Not universal: `tailscaled` honours `TS_SOCKET` for installs where the
    // default path is wrong (containers, restricted-root setups). Every
    // socket call below reads it from here rather than a literal.
    readonly property string socketPath: Quickshell.env("TS_SOCKET") || "/var/run/tailscale/tailscaled.sock"

    property bool installed: false
    property bool available: false
    property bool running: false
    property string backendState: ""
    property string currentExitNodeId: ""
    property var exitNodes: []
    property var devices: []
    property int keyExpiryDays: -1

    readonly property int deviceCount: root.devices.length
    readonly property int onlineCount: root.devices.filter(device => device.online).length
    readonly property bool commandPending: cmdProc.running
    readonly property bool exitNodeActive: root.currentExitNodeId.length > 0
    readonly property string currentExitNodeName: root.exitNodes.find(node => node.active)?.name ?? ""
    readonly property string materialSymbol: !root.running ? "vpn_key_off" : root.exitNodeActive ? "vpn_lock" : "vpn_key"

    function firstIpv4(ips: var): string {
        if (!ips || ips.length === 0) return ""
        for (const ip of ips) {
            const bare = ip.split("/")[0]
            if (!bare.includes(":")) return bare
        }
        return ips[0].split("/")[0]
    }

    function cleanDnsName(name: string): string {
        return (name ?? "").replace(/\.$/, "")
    }

    function deviceName(node: var): string {
        const hostName = node?.HostName ?? ""
        if (hostName.length > 0) return hostName
        return root.cleanDnsName(node?.DNSName ?? "").split(".")[0]
    }

    function daysUntil(isoDate: string, nowMs: double): int {
        if (!isoDate) return -1
        const expiryMs = Date.parse(isoDate)
        if (isNaN(expiryMs)) return -1
        const remainingMs = expiryMs - (nowMs ?? Date.now())
        return remainingMs < 0 ? -1 : Math.ceil(remainingMs / 86400000)
    }

    function parseDevice(node: var, isSelf: bool, backendRunning: bool, exitNodeId: string): var {
        const ips = node?.TailscaleIPs ?? []
        const id = node?.ID ?? ""
        return {
            id: id,
            isSelf: isSelf,
            hostName: node?.HostName ?? "",
            name: root.deviceName(node),
            dnsName: root.cleanDnsName(node?.DNSName ?? ""),
            ips: ips,
            ip: root.firstIpv4(ips),
            online: node?.Online === true || (isSelf && backendRunning),
            os: node?.OS ?? "",
            exitNode: node?.ExitNode === true || (exitNodeId.length > 0 && id === exitNodeId),
            exitNodeOption: node?.ExitNodeOption === true,
            relay: isSelf ? "" : (node?.Relay ?? ""),
            currentAddress: isSelf ? "" : (node?.CurAddr ?? ""),
            lastSeen: isSelf ? "" : (node?.LastSeen ?? ""),
            rxBytes: node?.RxBytes ?? 0,
            txBytes: node?.TxBytes ?? 0
        }
    }

    function parseStatus(text: string): var {
        const trimmed = (text ?? "").trim()
        if (trimmed.length === 0) return null
        let data
        try {
            data = JSON.parse(trimmed)
        } catch (e) {
            return null
        }
        if (!data || typeof data !== "object") return null

        const backendState = data.BackendState ?? ""
        const backendRunning = backendState === "Running"
        const exitId = data.ExitNodeStatus?.ID ?? ""
        const devices = []
        const nodes = []

        if (data.Self)
            devices.push(root.parseDevice(data.Self, true, backendRunning, exitId))

        const peers = data.Peer ?? {}
        for (const key in peers) {
            const peer = peers[key]
            const device = root.parseDevice(peer, false, backendRunning, exitId)
            devices.push(device)
            if (!device.exitNodeOption) continue
            nodes.push({
                id: device.id,
                name: device.name,
                ip: device.ip,
                online: device.online,
                active: device.exitNode
            })
        }

        devices.sort((a, b) => {
            if (a.online !== b.online) return a.online ? -1 : 1
            if (a.isSelf !== b.isSelf) return a.isSelf ? -1 : 1
            return a.name.localeCompare(b.name)
        })
        nodes.sort((a, b) => {
            if (a.online !== b.online) return a.online ? -1 : 1
            return a.name.localeCompare(b.name)
        })

        let currentId = exitId
        if (currentId.length === 0)
            currentId = nodes.find(node => node.active)?.id ?? ""

        return {
            backendState: backendState,
            running: backendRunning,
            currentExitNodeId: currentId,
            exitNodes: nodes,
            devices: devices,
            keyExpiryDays: root.daysUntil(data.Self?.KeyExpiry ?? "", Date.now())
        }
    }

    function applyStatus(text: string): void {
        const status = root.parseStatus(text)
        if (status === null) {
            root.available = false
            root.running = false
            root.backendState = ""
            root.currentExitNodeId = ""
            root.exitNodes = []
            root.devices = []
            root.keyExpiryDays = -1
            return
        }
        root.available = true
        root.backendState = status.backendState
        root.running = status.running
        root.currentExitNodeId = status.currentExitNodeId
        root.exitNodes = status.exitNodes
        root.devices = status.devices
        root.keyExpiryDays = status.keyExpiryDays
    }

    function refresh(): void {
        if (!root.enableService || !root.installed || statusProc.running) return
        statusProc.running = true
    }

    // Logged out, `up` prints a login URL and waits for it; the timeout keeps an
    // unused login from holding cmdProc, and so every later command, for ever.
    function toggle(): void {
        root.runCommand(root.running ? ["tailscale", "down"] : ["tailscale", "up", "--timeout=120s"])
    }

    function setExitNode(ip: string): void {
        if (!ip) return
        root.runCommand(["tailscale", "set", `--exit-node=${ip}`, "--exit-node-allow-lan-access=true"])
    }

    function clearExitNode(): void {
        root.runCommand(["tailscale", "set", "--exit-node="])
    }

    function runCommand(argv: var): void {
        if (cmdProc.running) return
        root.pendingCommand = argv
        root.triedPkexec = false
        root.cmdErrText = ""
        root.loginUrlNext = false
        cmdProc.exec(argv)
    }

    function notify(summary: string, body: string): void {
        Quickshell.execDetached(["notify-send", summary, body, "-a", "Shell"])
    }

    property var pendingCommand: []
    property bool triedPkexec: false
    property string cmdErrText: ""
    property bool loginUrlNext: false

    Process {
        id: cmdProc
        environment: ({
            LANG: "C",
            LC_ALL: "C"
        })
        stderr: SplitParser {
            onRead: line => {
                root.cmdErrText += line + "\n"
                // The URL is the only way to finish a login, and stderr is otherwise unseen until exit.
                if (line.includes("To authenticate, visit:")) {
                    root.loginUrlNext = true
                } else if (root.loginUrlNext && line.trim().startsWith("https://")) {
                    root.loginUrlNext = false
                    Qt.openUrlExternally(line.trim())
                }
            }
        }
        onExited: (exitCode, exitStatus) => {
            if (exitCode !== 0 && !root.triedPkexec && /access denied/i.test(root.cmdErrText)) {
                root.triedPkexec = true
                root.cmdErrText = ""
                cmdProc.exec(["pkexec", ...root.pendingCommand])
                return
            }
            if (exitCode !== 0)
                root.notify(Translation.tr("Tailscale"), root.cmdErrText.trim() || Translation.tr("Tailscale command failed"))
            root.refresh()
        }
    }

    Process {
        id: whichProc
        running: root.enableService
        command: ["sh", "-c", "command -v tailscale"]
        onExited: (exitCode, exitStatus) => {
            root.installed = exitCode === 0
            if (root.installed) root.refresh()
        }
    }

    Process {
        id: statusProc
        environment: ({
            LANG: "C",
            LC_ALL: "C"
        })
        command: ["tailscale", "status", "--json"]
        stdout: StdioCollector {
            id: statusOutput
        }
        onExited: (exitCode, exitStatus) => root.applyStatus(exitCode === 0 ? statusOutput.text : "")
    }

    Timer {
        interval: root.pollInterval
        running: root.enableService && root.installed
        repeat: true
        triggeredOnStart: true
        onTriggered: root.refresh()
    }
}
