pragma Singleton
pragma ComponentBehavior: Bound

import Quickshell
import Quickshell.Io
import QtQuick
import qs.modules.common

/**
 * Wireless debugging without the typing: the phone's ports come from adb's
 * own mDNS browser (`adb mdns services`), pairing is a QR code the phone's
 * "Pair device with QR code" screen scans, and once adb sees the phone, one
 * action grants KDE Connect the permissions the Phone tab's features need.
 *
 * PhoneDeps keeps the tool facts and the two commands that change what adb
 * can see (`adb pair`, `adb connect`); this file decides WHAT to pair with
 * and connect to.
 *
 * QR pairing is Android Studio's protocol: the code carries
 * `WIFI:T:ADB;S:<name>;P:<password>;;`, the phone then advertises
 * `_adb-tls-pairing._tcp` under that name, and `adb pair host:port password`
 * finishes it. The name and password are drawn from /dev/urandom per code.
 */
Singleton {
    id: root

    readonly property string kdeConnectPackage: "org.kde.kdeconnect_tp"
    readonly property int qrTimeoutMs: 120000
    readonly property int qrPollMs: 1500

    // ---- pure logic ------------------------------------------------------

    // `adb mdns services` prints a header, then `name\ttype\thost:port` per
    // service. Some adb builds end the type with the DNS root dot.
    function parseMdnsServices(text: string): var {
        const out = [];
        for (const raw of String(text ?? "").split("\n")) {
            const cells = raw.trim().split(/\s+/);
            if (cells.length < 3) continue;
            const type = cells[1].replace(/\.$/, "");
            if (!/^_adb/.test(type)) continue;
            const parts = PhoneDeps.splitAddress(cells[2]);
            if (!parts || parts.port.length === 0) continue;
            out.push({ name: cells[0], type: type, host: parts.host, port: parts.port, address: cells[2] });
        }
        return out;
    }

    // The phone KDE Connect already reaches wins when several advertise.
    function pickRecord(records: var, type: string, preferredHost: string): var {
        const list = (records ?? []).filter(r => r.type === type);
        const want = String(preferredHost ?? "").trim();
        return list.find(r => want.length > 0 && r.host === want) ?? list[0] ?? null;
    }

    // An mDNS answer can carry an address adb cannot dial (an IPv6 link-local
    // one); KDE Connect's IPv4 address plus the advertised port can.
    function connectAddressFor(record: var, preferredHost: string): string {
        if (!record) return "";
        const host = String(preferredHost ?? "").trim();
        const dialable = /^\d{1,3}(\.\d{1,3}){3}$/.test(record.host);
        return (dialable || host.length === 0) ? record.address : host + ":" + record.port;
    }

    // qrencode's ASCII output draws a dark module as "##" and a light one as
    // two spaces; each row becomes a string of "1"/"0".
    function parseQrMatrix(lines: var): var {
        const rows = [];
        for (const line of lines ?? []) {
            if (line.length === 0) continue;
            let row = "";
            for (let i = 0; i < line.length; i += 2) row += line.charAt(i) === "#" ? "1" : "0";
            rows.push(row);
        }
        return rows;
    }

    function permissionSteps(): var {
        return [
            { key: "notifications", label: Translation.tr("Notification access"), detail: Translation.tr("Mirrors the phone's notifications here") },
            { key: "contacts", label: Translation.tr("Contacts"), detail: Translation.tr("The contacts page and caller names") },
            { key: "postNotifications", label: Translation.tr("Show notifications"), detail: Translation.tr("Pairing and ring prompts on the phone (Android 13+)") },
            { key: "storage", label: Translation.tr("All files access"), detail: Translation.tr("Browsing the phone's files") },
            { key: "clipboard", label: Translation.tr("Clipboard sync"), detail: Translation.tr("Sending the phone's clipboard to this PC") }
        ];
    }

    function permissionCommands(key: string, serial: string, listener: string): var {
        const shell = ["adb", "-s", serial, "shell"];
        const pkg = root.kdeConnectPackage;
        switch (key) {
        case "notifications": return [shell.concat(["cmd", "notification", "allow_listener", listener])];
        case "contacts": return [shell.concat(["pm", "grant", pkg, "android.permission.READ_CONTACTS"])];
        case "postNotifications": return [shell.concat(["pm", "grant", pkg, "android.permission.POST_NOTIFICATIONS"])];
        case "storage": return [shell.concat(["appops", "set", "--uid", pkg, "MANAGE_EXTERNAL_STORAGE", "allow"])];
        case "clipboard": return [
            shell.concat(["pm", "grant", pkg, "android.permission.READ_LOGS"]),
            shell.concat(["appops", "set", pkg, "SYSTEM_ALERT_WINDOW", "allow"])
        ];
        }
        return [];
    }

    // `cmd package query-services --components` prints one component per
    // line; KDE Connect's notification listener is the one in its package.
    function listenerComponent(text: string): string {
        for (const raw of String(text ?? "").split("\n")) {
            const line = raw.trim();
            if (line.indexOf(root.kdeConnectPackage + "/") === 0) return line;
        }
        return "";
    }

    // `adb shell` returns the remote exit code, but `pm` has printed its
    // refusals with a zero exit on some releases, so the text is read too.
    function commandSucceeded(exitCode: int, text: string): bool {
        return exitCode === 0 && !/exception|error|failure|unknown|denied|not found/i.test(text);
    }

    // ---- discovery -------------------------------------------------------

    property var mdnsRecords: []
    property var mdnsCallbacks: []

    function queryMdns(callback: var): void {
        root.mdnsCallbacks = root.mdnsCallbacks.concat([callback]);
        if (!mdnsProc.running) mdnsProc.running = true;
    }

    Process {
        id: mdnsProc
        // Bounded: a wedged adb server would otherwise hold every caller
        // (auto-connect, QR polling) on a query that never answers.
        command: ["timeout", "10", "adb", "mdns", "services"]
        environment: ({ LANG: "C", LC_ALL: "C" })
        stdout: StdioCollector { id: mdnsOut }
        stderr: StdioCollector {}
        onExited: (exitCode, exitStatus) => {
            root.mdnsRecords = exitCode === 0 ? root.parseMdnsServices(mdnsOut.text) : [];
            const callbacks = root.mdnsCallbacks;
            root.mdnsCallbacks = [];
            for (const callback of callbacks) callback(root.mdnsRecords);
        }
    }

    // The manual form's "Find the ports": idle | searching | done
    property string portsState: "idle"
    property string pairingAddress: ""
    property string connectAddress: ""

    function findPorts(): void {
        if (!PhoneDeps.adb || root.portsState === "searching") return;
        root.portsState = "searching";
        root.queryMdns(records => {
            const host = PhoneDeps.preferredWirelessHost();
            root.pairingAddress = root.pickRecord(records, "_adb-tls-pairing._tcp", host)?.address ?? "";
            root.connectAddress = root.connectAddressFor(root.pickRecord(records, "_adb-tls-connect._tcp", host), host);
            root.portsState = "done";
        });
    }

    // ---- auto-connect ----------------------------------------------------

    // idle | searching | notFound | connecting
    property string autoState: "idle"

    // Dials the phone: its mDNS record when it is advertising, otherwise the
    // last address a connect reached (unicast TCP gets through where a
    // power-saving phone drops the multicast). Callers decide whether adb
    // already has a phone: the Connect button only shows while it has none,
    // and `keepConnected()` asks `adb devices` first, so nothing here trusts
    // a remembered answer.
    function autoConnect(): void {
        if (!PhoneDeps.adb) return;
        if (root.autoState === "searching" || PhoneDeps.connectState === "busy") return;
        root.autoState = "searching";
        root.queryMdns(records => {
            const host = PhoneDeps.preferredWirelessHost();
            const advertised = root.connectAddressFor(root.pickRecord(records, "_adb-tls-connect._tcp", host), host);
            const address = advertised || (Persistent.states?.phone?.lastAdbAddress ?? "");
            if (address.length === 0) {
                root.autoState = "notFound";
                return;
            }
            root.connectAddress = address;
            root.autoState = "connecting";
            PhoneDeps.connectWireless(address);
            // A connect refused before it starts never goes busy, so it
            // would never report back either.
            if (PhoneDeps.connectState !== "busy") root.autoState = "idle";
        });
    }

    // The Phone tab calls this every few seconds while it is on screen. adb
    // drops a Wi-Fi transport whenever the phone sleeps, roams or restarts
    // Wireless debugging, and a phone can start advertising long after the
    // tab opened, so `adb devices` is re-asked each time and an empty answer
    // goes straight to `autoConnect()`.
    property bool reconnectPending: false

    function keepConnected(): void {
        if (!PhoneDeps.adb) return;
        root.reconnectPending = true;
        PhoneDeps.refreshAdbDevices();
    }

    Connections {
        target: PhoneDeps
        function onConnectStateChanged(): void {
            if (PhoneDeps.connectState === "ok" && Persistent.ready)
                Persistent.states.phone.lastAdbAddress = PhoneDeps.connectTarget;
            if (root.autoState === "connecting" && PhoneDeps.connectState !== "busy")
                root.autoState = "idle";
        }
        function onAdbDevicesAnswered(): void {
            if (!root.reconnectPending) return;
            root.reconnectPending = false;
            if (!PhoneDeps.adbDevice) root.autoConnect();
        }
    }

    // ---- QR pairing ------------------------------------------------------

    // idle | generating | waiting | pairing | paired | failed
    property string qrState: "idle"
    property string qrMessage: ""
    property var qrMatrix: []
    property string qrName: ""
    property string qrPassword: ""
    property real qrStartedAt: 0

    function startQrPairing(): void {
        if (!PhoneDeps.adb || !PhoneDeps.qrencode) return;
        if (root.qrState === "generating" || root.qrState === "pairing") return;
        root.qrState = "generating";
        root.qrMessage = "";
        root.qrMatrix = [];
        qrProc.running = true;
    }

    function cancelQrPairing(): void {
        qrPoll.stop();
        if (root.qrState === "waiting" || root.qrState === "generating") root.qrState = "idle";
    }

    function failQr(message: string): void {
        qrPoll.stop();
        root.qrState = "failed";
        root.qrMessage = message;
    }

    // Constant argv: the name and password are made inside the script, so
    // nothing typed or received is ever interpolated into it. The script
    // prints the name, the password, then the code.
    Process {
        id: qrProc
        command: ["sh", "-c", "n=custard-$(tr -dc a-z0-9 </dev/urandom | head -c 6); p=$(tr -dc A-Za-z0-9 </dev/urandom | head -c 12); printf '%s\\n%s\\n' \"$n\" \"$p\"; qrencode -t ASCII -m 0 -l M \"WIFI:T:ADB;S:$n;P:$p;;\""]
        stdout: StdioCollector { id: qrOut }
        stderr: StdioCollector { id: qrErr }
        onExited: (exitCode, exitStatus) => {
            if (root.qrState !== "generating") return;
            const lines = qrOut.text.split("\n");
            root.qrName = lines[0] ?? "";
            root.qrPassword = lines[1] ?? "";
            root.qrMatrix = root.parseQrMatrix(lines.slice(2));
            if (exitCode !== 0 || root.qrMatrix.length === 0 || root.qrPassword.length === 0) {
                root.failQr(PhoneDeps.firstMeaningfulLine(qrErr.text) || Translation.tr("qrencode could not draw the code"));
                return;
            }
            root.qrState = "waiting";
            root.qrStartedAt = Date.now();
            qrPoll.restart();
        }
    }

    Timer {
        id: qrPoll
        interval: root.qrPollMs
        repeat: true
        onTriggered: root.queryMdns(records => {
            if (root.qrState !== "waiting") return;
            const record = records.find(r => r.type === "_adb-tls-pairing._tcp" && r.name === root.qrName);
            if (record) {
                qrPoll.stop();
                root.qrState = "pairing";
                pairGuard.restart();
                pairProc.exec(["adb", "pair", record.address, root.qrPassword]);
            } else if (Date.now() - root.qrStartedAt > root.qrTimeoutMs) {
                root.failQr(Translation.tr("No phone scanned the code within two minutes."));
            }
        })
    }

    Process {
        id: pairProc
        stdout: StdioCollector { id: pairOut }
        stderr: StdioCollector { id: pairErr }
        onExited: (exitCode, exitStatus) => {
            pairGuard.stop();
            const result = PhoneDeps.parsePairResult(exitCode, pairOut.text, pairErr.text);
            if (!result.ok) {
                root.failQr(result.message || Translation.tr("adb could not pair"));
                return;
            }
            root.qrState = "paired";
            root.qrMessage = result.message;
            // The phone advertises its connect port once paired.
            connectAfterPair.restart();
        }
    }

    Timer {
        id: pairGuard
        interval: PhoneDeps.adbActionTimeoutMs
        onTriggered: if (pairProc.running) pairProc.signal(15)
    }

    Timer {
        id: connectAfterPair
        interval: 1500
        onTriggered: root.autoConnect()
    }

    // ---- KDE Connect permissions -----------------------------------------

    // [{ key, label, detail, state: pending | ok | failed, message }]
    property var permissionResults: []
    property bool permissionsRunning: false
    property string permissionsError: ""

    function setPermission(key: string, state: string, message: string): void {
        root.permissionResults = root.permissionResults.map(r =>
            r.key === key ? Object.assign({}, r, { state: state, message: message }) : r);
    }

    function grantPermissions(): void {
        if (root.permissionsRunning || !PhoneDeps.adb) return;
        root.permissionsRunning = true;
        root.permissionsError = "";
        root.permissionResults = root.permissionSteps().map(s => Object.assign({ state: "pending", message: "" }, s));
        root.run(["adb", "devices"], (text, code) => {
            const serial = PhoneContacts.adbSerialFromDevices(text);
            if (serial.length === 0) {
                root.permissionsError = Translation.tr("No phone is on ADB.");
                root.permissionResults = [];
                root.permissionsRunning = false;
                return;
            }
            const query = ["adb", "-s", serial, "shell", "cmd", "package", "query-services", "--components",
                           "-a", "android.service.notification.NotificationListenerService"];
            root.run(query, (out, rc) => root.grantStep(0, serial, root.listenerComponent(out)));
        });
    }

    function grantStep(index: int, serial: string, listener: string): void {
        const steps = root.permissionSteps();
        if (index >= steps.length) {
            root.permissionsRunning = false;
            return;
        }
        const key = steps[index].key;
        if (key === "notifications" && listener.length === 0) {
            root.setPermission(key, "failed", Translation.tr("KDE Connect's notification listener was not found. Is KDE Connect installed on the phone?"));
            root.grantStep(index + 1, serial, listener);
            return;
        }
        const commands = root.permissionCommands(key, serial, listener);
        const runAll = (i, failure) => {
            if (i >= commands.length) {
                root.setPermission(key, failure.length > 0 ? "failed" : "ok", failure);
                root.grantStep(index + 1, serial, listener);
                return;
            }
            root.run(commands[i], (out, rc) => {
                const ok = root.commandSucceeded(rc, out);
                runAll(i + 1, failure.length > 0 || ok ? failure
                    : (PhoneDeps.firstMeaningfulLine(out) || Translation.tr("adb exited with %1").arg(rc)));
            });
        };
        runAll(0, "");
    }

    // ---- the serialized command queue ------------------------------------

    property var callQueue: []
    property var activeCallback: null

    function run(argv: var, callback: var): void {
        root.callQueue.push({ argv: argv, callback: callback });
        root.pump();
    }

    function pump(): void {
        if (cmdProc.running || root.callQueue.length === 0) return;
        const next = root.callQueue.shift();
        root.activeCallback = next.callback;
        cmdProc.exec(next.argv);
    }

    // stdout and stderr together: pm and appops report refusals on either.
    Process {
        id: cmdProc
        environment: ({ LANG: "C", LC_ALL: "C" })
        stdout: StdioCollector { id: cmdOut }
        stderr: StdioCollector { id: cmdErr }
        onExited: (exitCode, exitStatus) => {
            const callback = root.activeCallback;
            root.activeCallback = null;
            callback?.(cmdOut.text + "\n" + cmdErr.text, exitCode);
            root.pump();
        }
    }
}
