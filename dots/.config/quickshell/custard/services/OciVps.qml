pragma Singleton
pragma ComponentBehavior: Bound

import Quickshell
import Quickshell.Io
import QtQuick
import qs.modules.common
import qs.modules.common.functions

/**
 * Every Oracle Cloud account in ~/.oci/config, for the left sidebar's VPS panel.
 *
 * Detection is two-staged like Tailscale.qml: `configured` (the config file
 * exists, checked once at startup) gates everything, and `available` (the last
 * poll returned a document with at least one readable account) tracks whether
 * Oracle answered. UI hides entirely when !configured and degrades when
 * !available.
 *
 * ONE PROFILE IS ONE ACCOUNT, AND ITS ALLOWANCE IS ITS OWN. Each account in the
 * list carries its own tenancy block - two accounts are two independent Always
 * Free grants, never one pooled total - and its own instances. An account that
 * fails to read carries `ok: false` and an error instead of disappearing, so an
 * expired key in one profile cannot blank out the other.
 *
 * The numbers are Oracle's own metered quantities, read from the Usage API by
 * scripts/oci/vps_status.py, not the shape multiplied by elapsed time: an
 * instance resized mid-month has consumed more than its current shape implies,
 * and the naive product silently under-reports it. Live utilisation comes from
 * Monitoring in the same pass.
 *
 * The poll is deliberately slow. Metered usage moves once a day, and the APIs
 * are rate-limited per tenancy, so a sidebar that is opened and closed all day
 * must not turn into a request loop.
 */
Singleton {
    id: root

    readonly property int pollInterval: Config.options.sidebar?.ociVps?.pollInterval ?? 900000
    readonly property bool enableService: Config.options.sidebar?.ociVps?.enable ?? true

    // ---- detection ----
    property bool configured: false
    property bool loading: false
    property string lastError: ""
    property string generatedAt: ""

    // [{profile, ok, region, tenancyId, attributed, error, tenancy: {...},
    //   instances: [{id, name, state, shape, ocpus, memoryGb, live, storage,
    //                usage}]}]
    property var accounts: []

    readonly property var readableAccounts: root.accounts.filter(account => account.ok === true)
    readonly property bool available: root.readableAccounts.length > 0
    readonly property int accountCount: root.accounts.length
    readonly property int instanceCount:
        root.readableAccounts.reduce((total, account) => total + (account.instances?.length ?? 0), 0)
    readonly property int runningCount:
        root.readableAccounts.reduce((total, account) => total
            + (account.instances ?? []).filter(instance => instance.state === "RUNNING").length, 0)

    // ---- lifecycle actions ----
    // Keyed by instance OCID: with several accounts on screen, one pending
    // action must arm one card, and a display name is unique only inside a
    // compartment.
    property string pendingInstanceId: ""
    property string pendingAction: ""
    readonly property bool actionPending: root.pendingInstanceId.length > 0

    function instanceIsPending(instanceId: string): bool {
        return root.pendingInstanceId === instanceId
    }

    // A state the API is still moving through. Offering buttons here would
    // queue a second action against a transition already under way.
    function inTransition(state: string): bool {
        return ["STARTING", "STOPPING", "CREATING_IMAGE"].includes(state)
    }

    function canStart(instance: var): bool {
        return instance?.state === "STOPPED" && !root.instanceIsPending(instance?.id ?? "")
    }

    function canStop(instance: var): bool {
        return instance?.state === "RUNNING" && !root.instanceIsPending(instance?.id ?? "")
    }

    function canReboot(instance: var): bool {
        return root.canStop(instance)
    }

    /**
     * The worst of one account's three allowances, so a single glance answers
     * "is anything about to cost money" for that account.
     */
    function accountStatus(account: var): string {
        const order = ["safe", "watch", "critical", "over"]
        const tenancy = account?.tenancy
        const states = [tenancy?.freeTier?.ocpu?.status, tenancy?.freeTier?.memory?.status,
            tenancy?.egress?.status]
        let worst = "safe"
        for (const status of states) {
            if (!status) continue
            if (order.indexOf(status) > order.indexOf(worst)) worst = status
        }
        return worst
    }

    // The worst across every account, for the tab icon. Accounts are not summed
    // - each has its own grant - but the tab has one glyph, so it reports the
    // account in the most trouble.
    readonly property string worstStatus: {
        const order = ["safe", "watch", "critical", "over"]
        let worst = "safe"
        for (const account of root.readableAccounts) {
            const status = root.accountStatus(account)
            if (order.indexOf(status) > order.indexOf(worst)) worst = status
        }
        return worst
    }

    readonly property string materialSymbol: !root.available ? "cloud_off"
        : root.worstStatus === "safe" ? "cloud_done" : "cloud_alert"

    /**
     * A quantity of hours or gigabytes, at a readable magnitude.
     * Terabytes are spelled out because the free egress allowance is quoted in
     * them, and 10000 GB reads as a smaller number than it is.
     */
    function formatGb(value: real): string {
        if (!isFinite(value)) return "-"
        if (value >= 1000) return (value / 1000).toFixed(2) + " TB"
        if (value >= 1) return value.toFixed(1) + " GB"
        return (value * 1000).toFixed(0) + " MB"
    }

    function formatHours(value: real): string {
        if (!isFinite(value)) return "-"
        return value >= 1000 ? Math.round(value).toLocaleString(Qt.locale(), "f", 0)
            : value.toFixed(1)
    }

    /**
     * A throughput in bytes per second. Decimal units, matching how Oracle
     * quotes both the allowance and the shape's bandwidth.
     */
    function formatRate(bytesPerSecond: real): string {
        if (bytesPerSecond < 0 || !isFinite(bytesPerSecond)) return "-"
        if (bytesPerSecond >= 1e6) return (bytesPerSecond / 1e6).toFixed(2) + " MB/s"
        if (bytesPerSecond >= 1e3) return (bytesPerSecond / 1e3).toFixed(0) + " kB/s"
        return Math.round(bytesPerSecond) + " B/s"
    }

    /**
     * A live reading the agent did not report. Absent and zero are different
     * facts: zero load is a working agent saying nothing is happening.
     */
    function liveValue(instance: var, field: string): real {
        const value = instance?.live?.[field]
        return (value === undefined || value === null) ? -1 : value
    }

    // Graph.qml wants values already in 0-1. Scaling against the series' own
    // peak keeps a resize legible as a step: the tall days stay tall.
    function normalize(series: var, field: string): var {
        const values = (series ?? []).map(point => point[field] ?? 0)
        if (values.length === 0) return []
        const peak = Math.max.apply(null, values)
        if (!(peak > 0)) return []
        return values.map(value => value / peak)
    }

    function peakOf(series: var, field: string): real {
        const values = (series ?? []).map(point => point[field] ?? 0)
        return values.length > 0 ? Math.max.apply(null, values) : 0
    }

    function applyStatus(text: string): void {
        let document
        try {
            document = JSON.parse(text)
        } catch (error) {
            root.accounts = []
            root.lastError = "unreadable response from vps_status.py"
            return
        }
        if (!document?.ok) {
            root.accounts = []
            root.lastError = document?.error ?? "unknown failure"
            return
        }
        root.accounts = document.accounts ?? []
        root.generatedAt = document.generatedAt ?? ""
        // A document that parsed but named no readable account still has
        // something to say, and it is the first account's own error.
        root.lastError = root.available
            ? ""
            : (root.accounts.find(account => account.error)?.error ?? "")
    }

    function refresh(): void {
        if (!root.configured || statusProc.running) return
        root.loading = true
        statusProc.running = true
    }

    /**
     * The result of a lifecycle action. The reported state is trusted over the
     * one polling last saw, then a refresh is asked for anyway: the API answers
     * with the transitional state (STOPPING), not the settled one.
     */
    function applyActionResult(text: string): void {
        let document
        try {
            document = JSON.parse(text)
        } catch (error) {
            root.lastError = "unreadable response to a lifecycle action"
            return
        }
        if (!document?.ok) {
            root.lastError = document?.error ?? "the action was refused"
            return
        }
        if (document.state && document.id) root.applyInstanceState(document.id, document.state)
        root.lastError = ""
    }

    /**
     * Move one instance's state in place. Reassigning `accounts` wholesale is
     * what makes the card redraw; mutating the nested object alone changes
     * nothing a binding is watching.
     */
    function applyInstanceState(instanceId: string, state: string): void {
        root.accounts = root.accounts.map(account => {
            if (!(account.instances ?? []).some(instance => instance.id === instanceId))
                return account
            return Object.assign({}, account, {
                instances: account.instances.map(instance => instance.id === instanceId
                    ? Object.assign({}, instance, {state: state})
                    : instance)
            })
        })
    }

    function performAction(action: string, profile: string, instanceId: string): void {
        if (!root.configured || actionProc.running || !instanceId) return
        root.pendingInstanceId = instanceId
        root.pendingAction = action
        actionProc.command = [
            "python3",
            FileUtils.trimFileProtocol(`${Directories.scriptPath}/oci/vps_status.py`),
            "--profile", profile,
            "--instance-id", instanceId,
            "--action", action
        ]
        actionProc.running = true
    }

    Process {
        id: detectProc
        running: true
        command: ["test", "-f", `${Quickshell.env("HOME")}/.oci/config`]
        onExited: (exitCode, exitStatus) => {
            root.configured = exitCode === 0
            if (root.configured && root.enableService) root.refresh()
        }
    }

    Process {
        id: statusProc
        // No profile argument: every account in ~/.oci/config is read, because
        // which accounts exist is the config file's answer rather than a
        // setting to keep in step with it.
        command: [
            "python3",
            FileUtils.trimFileProtocol(`${Directories.scriptPath}/oci/vps_status.py`)
        ]
        stdout: StdioCollector {
            id: statusCollector
        }
        onExited: (exitCode, exitStatus) => {
            root.loading = false
            if (exitCode === 0) {
                root.applyStatus(statusCollector.text)
            } else {
                root.accounts = []
                root.lastError = `vps_status.py exited ${exitCode}`
            }
        }
    }

    Process {
        id: actionProc
        stdout: StdioCollector {
            id: actionCollector
        }
        onExited: (exitCode, exitStatus) => {
            root.pendingInstanceId = ""
            root.pendingAction = ""
            if (exitCode === 0) {
                root.applyActionResult(actionCollector.text)
            } else {
                root.lastError = `the action exited ${exitCode}`
            }
            // Settle the transitional state the API just reported.
            root.refresh()
        }
    }

    Timer {
        interval: root.pollInterval
        running: root.configured && root.enableService
        repeat: true
        triggeredOnStart: false
        onTriggered: root.refresh()
    }
}
