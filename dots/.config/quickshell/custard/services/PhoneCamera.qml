pragma Singleton
pragma ComponentBehavior: Bound

import Quickshell
import Quickshell.Io
import QtQuick
import qs.modules.common

/**
 * The phone as a webcam (docs/superpowers/specs/2026-08-27-phone-tab-design.md, W3).
 *
 * Two backends stream the phone's camera into a v4l2loopback device:
 *   scrcpy (preferred) - `scrcpy --video-source=camera --v4l2-sink=...` over
 *     adb, no app on the phone; needs scrcpy 3+, adb, Android 12+ and the
 *     loopback module LOADED (it writes to an existing node).
 *   DroidCam (optional fallback) - `droidcam-cli` talking to the DroidCam
 *     app over USB or Wi-Fi.
 * scrcpy is chosen whenever it can run and adb sees the phone; otherwise
 * DroidCam if it is installed; otherwise scrcpy, whose failure then says
 * what is missing.
 *
 * Either stream is launched DETACHED through scripts/phone/droidcam_session.sh
 * (sessions `scrcpy-cam` and `video`) - the pidfile is the binary's own - so
 * the webcam survives a shell restart and is re-adopted at boot from the
 * session's state file. No streaming Process lives here: every command is a
 * one-shot argv through one serialized queue, and liveness is the session
 * script's `status` verb on a watchdog.
 *
 * DroidCam's connection, USB first: an explicit `connection: "usb"` or a
 * configured Wi-Fi address is taken as written; otherwise `adb get-state`
 * answering `device` wins, then the first address KDE Connect reports.
 *
 * The preview PLAYER is the one process this file owns outright, and it is
 * deliberately the opposite arrangement to the stream's: the stream outlives
 * the shell because a webcam other applications are using has to, while a
 * preview is a view of that stream and its lifetime is the session's. See
 * the `previewProc` block for what "owned" buys and what it costs.
 *
 * Everything between the sync markers is kept byte-for-byte in sync with
 * the logic-only double (tests/imports/testservices/PhoneCamera.qml);
 * tests/test_phone_sessions_contract.py enforces it.
 */
Singleton {
    id: root

    readonly property bool scrcpyReady: PhoneDeps.scrcpy && PhoneDeps.adb && PhoneDeps.scrcpyMajor >= 3
        && PhoneDeps.v4l2loopbackLoaded
    readonly property bool droidcamReady: PhoneDeps.droidcamCli
        && (PhoneDeps.v4l2loopbackLoaded || PhoneDeps.v4l2loopbackInstalled)
    readonly property bool available: root.scrcpyReady || root.droidcamReady
    readonly property string preferredBackend: (root.scrcpyReady && PhoneDeps.adbDevice) ? "scrcpy"
        : root.droidcamReady ? "droidcam" : root.scrcpyReady ? "scrcpy" : ""
    // Either link will do: scrcpy and DroidCam's USB mode ride adb, and
    // KDE Connect only ever supplied an address.
    readonly property bool deviceReachable: PhoneConnect.activeDevice?.reachable === true || PhoneDeps.adbDevice
    readonly property string activeDeviceId: String(PhoneConnect.activeDevice?.id ?? "")

    property bool connecting: false
    property bool active: false
    // unavailable | offline | connecting | ready | active
    readonly property string state: root.stateFor(root.available, root.deviceReachable, root.connecting, root.active)

    property string device: "" // /dev/videoN
    property string activeMode: "" // usb | wifi
    property string activeIp: ""
    property int activePort: 0
    property int sessionPid: 0
    property int startedAt: 0 // unix seconds
    property string lastError: ""
    property bool userStopped: false
    readonly property bool previewRunning: previewProc.running
    property string backend: "" // scrcpy | droidcam, while a session is up

    readonly property string sessionScript: `${Directories.scriptPath}/phone/droidcam_session.sh`
    readonly property int connectTimeoutMs: 9000
    readonly property int successAfterMs: 6000

    signal errorOccurred(string message)

    // BEGIN phone-camera logic (synced with tests/imports/testservices/PhoneCamera.qml)
    function stateFor(available: bool, reachable: bool, connecting: bool, active: bool): string {
        if (!available) return "unavailable";
        if (active) return "active";
        if (connecting) return "connecting";
        if (!reachable) return "offline";
        return "ready";
    }

    // `v4l2-ctl --list-devices` prints a name line per device followed by
    // its indented nodes. The first node under a DroidCam block wins; a
    // loopback block is the fallback.
    function parseV4l2Devices(text: string): string {
        const lines = (text ?? "").split("\n");
        const firstNodeUnder = (matcher) => {
            let inBlock = false;
            for (const raw of lines) {
                const line = raw.replace(/\s+$/, "");
                if (line.length === 0) continue;
                const isNode = /^\s+\/dev\/video\d+/.test(line);
                if (!isNode) {
                    inBlock = matcher.test(line);
                    continue;
                }
                if (inBlock) return line.trim();
            }
            return "";
        };
        return firstNodeUnder(/droid\s*cam/i) || firstNodeUnder(/loopback|dummy/i);
    }

    // droidcam-cli 2.1.5: single-dash flags, `-size=WxH`, then either
    // `adb <port>` or `<ip> <port>`. Facing is not a flag (the app decides);
    // 180 degrees is both flips.
    function droidcamArgs(conf: var, mode: string, ip: string, port: int): var {
        const c = conf ?? {};
        const args = ["droidcam-cli", "-nocontrols"];
        const size = String(c.resolution ?? "").trim();
        if (size.length > 0) args.push("-size=" + size);
        const rotate180 = Number(c.rotateDegrees) === 180;
        if (c.mirrorHorizontally || rotate180) args.push("-hflip");
        if (rotate180) args.push("-vflip");
        if (mode === "usb") args.push("adb", String(port));
        else args.push(String(ip), String(port));
        return args;
    }

    function sessionFor(backend: string): string {
        return backend === "scrcpy" ? "scrcpy-cam" : "video";
    }

    // scrcpy 3+: the camera straight into the loopback node, no window and no
    // audio. `--no-window`, not `--no-playback`: the latter still opens an
    // empty window, and closing it ends the stream. Facing, size, bit rate and
    // frame rate are real flags here; a mirror or a half turn is the capture
    // orientation ("flip" mirrors before rotating).
    function scrcpyCameraArgs(conf: var, targetArgs: var, device: string): var {
        const c = conf ?? {};
        const bitrate = Number(c.bitrateMbps) > 0 ? Math.round(Number(c.bitrateMbps)) : 8;
        const args = ["scrcpy"].concat(targetArgs ?? []).concat([
            "--video-source=camera",
            "--camera-facing=" + (c.cameraFacing === "back" ? "back" : "front"),
            "--no-audio", "--no-window", "--v4l2-sink=" + device,
            "--video-bit-rate=" + bitrate + "M"]);
        const size = String(c.resolution ?? "").trim();
        if (/^\d+x\d+$/.test(size)) args.push("--camera-size=" + size);
        // 0 is Android's own rate, which scrcpy uses when the flag is absent.
        if (Number(c.fps) > 0) args.push("--camera-fps=" + Math.round(Number(c.fps)));
        const rotate180 = Number(c.rotateDegrees) === 180;
        if (c.mirrorHorizontally || rotate180)
            args.push("--capture-orientation=" + (c.mirrorHorizontally ? "flip" : "") + (rotate180 ? "180" : "0"));
        return args;
    }

    // One `/dev/videoN<TAB>name` line per virtual video4linux node, which is
    // what v4l2loopback creates; the first one is the sink.
    function parseLoopbackNodes(text: string): string {
        for (const raw of String(text ?? "").split("\n")) {
            const node = raw.split("\t")[0].trim();
            if (/^\/dev\/video\d+$/.test(node)) return node;
        }
        return "";
    }

    // Where to connect, USB first. `adbState` is `adb get-state`'s answer
    // (or "" when adb is absent); `addresses` is what KDE Connect reports.
    function connectionPlan(conf: var, adbState: string, addresses: var): var {
        const c = conf ?? {};
        const port = Number(c.port) > 0 ? Number(c.port) : 4747;
        if (c.connection === "usb") return { mode: "usb", ip: "", port: port };
        const configured = String(c.wifiIp ?? "").trim();
        if (configured.length > 0) return { mode: "wifi", ip: configured, port: port };
        if (String(adbState ?? "").trim() === "device") return { mode: "usb", ip: "", port: port };
        for (let i = 0; i < (addresses?.length ?? 0); i++) {
            const address = String(addresses[i] ?? "").trim();
            if (address.length > 0) return { mode: "wifi", ip: address, port: port };
        }
        return { error: "Could not detect USB or Wi-Fi IP. Plug the phone in with USB debugging on, or set the phone's Wi-Fi IP from the DroidCam app in the webcam settings." };
    }

    // The preview player: mpv, else ffplay, else vlc. Empty when none is there.
    function previewCommand(device: string, deps: var): var {
        const d = deps ?? {};
        if (!device) return [];
        if (d.mpv) return ["mpv", "--profile=low-latency", "--no-fullscreen", "--no-osc",
                           "--title=custard webcam preview", "av://v4l2:" + device];
        if (d.ffplay) return ["ffplay", "-fflags", "nobuffer", "-framedrop",
                              "-window_title", "custard webcam preview", "-f", "v4l2", "-i", device];
        if (d.vlc) return ["vlc", "--no-video-title-show", "--no-fullscreen", "v4l2://" + device];
        return [];
    }

    // One `droidcam_session.sh status video` reply.
    function parseSessionStatus(text: string): var {
        try {
            const doc = JSON.parse((text ?? "").trim());
            if (!doc || typeof doc !== "object") return null;
            return {
                alive: doc.alive === true || doc.alive === "true",
                pid: parseInt(doc.pid) || 0,
                started: parseInt(doc.started) || 0,
                port: parseInt(doc.port) || 0,
                mode: String(doc.mode ?? ""),
                ip: String(doc.ip ?? ""),
                device: String(doc.device ?? "")
            };
        } catch (e) {
            return null;
        }
    }

    function fail(message: string): void {
        root.connecting = false;
        root.active = false;
        root.lastError = message;
        root.errorOccurred(message);
    }

    function start(): void {
        if (!root.available || root.connecting || root.active) return;
        if (!root.deviceReachable) {
            root.fail("No phone over ADB or KDE Connect - connect one first");
            return;
        }
        root.connecting = true;
        root.userStopped = false;
        root.lastError = "";
        root.backend = root.preferredBackend;
        if (root.backend === "scrcpy") {
            root.startScrcpy();
            return;
        }
        const conf = Config.options.phone.webcam;
        const direct = root.connectionPlan(conf, "", []);
        if (!direct.error) {
            root.launch(direct);
            return;
        }
        root.run(["adb", "get-state"], (text, code) => {
            const plan = root.connectionPlan(conf, code === 0 ? text : "",
                PhoneConnect.activeDevice?.reachableAddresses ?? []);
            if (plan.error) {
                root.fail(plan.error);
                return;
            }
            root.launch(plan);
        });
    }

    function startScrcpy(): void {
        root.run(["sh", "-c", "for d in /sys/devices/virtual/video4linux/video*; do [ -e \"$d/name\" ] && printf '/dev/%s\\t%s\\n' \"${d##*/}\" \"$(cat \"$d/name\")\"; done; true"], (text, code) => {
            if (!root.connecting) return;
            const node = root.parseLoopbackNodes(text);
            if (node.length === 0) {
                root.fail("v4l2loopback has no video device - load it with sudo modprobe v4l2loopback");
                return;
            }
            root.device = node;
            root.activeMode = "scrcpy";
            root.activeIp = "";
            root.activePort = 0;
            Persistent.states.phone.camera.lastMode = "scrcpy";
            const target = PhoneScrcpy.targetArgs(Config.options.phone.scrcpy, PhoneConnect.activeDevice);
            const argv = ["bash", root.sessionScript, "launch", "scrcpy-cam"]
                .concat(root.scrcpyCameraArgs(Config.options.phone.webcam, target, node));
            root.run(argv, (out, rc) => {
                if (!root.connecting) return;
                if (rc !== 0) {
                    root.fail("scrcpy did not start - is the phone on ADB?");
                    return;
                }
                root.sessionPid = parseInt(out) || 0;
                root.armConnectTimers();
            });
        });
    }

    function launch(plan: var): void {
        const conf = Config.options.phone.webcam;
        root.activeMode = plan.mode;
        root.activeIp = plan.ip;
        root.activePort = plan.port;
        Persistent.states.phone.camera.lastMode = plan.mode;
        Persistent.states.phone.camera.lastIp = plan.ip;
        Persistent.states.phone.camera.lastPort = plan.port;
        const argv = ["bash", root.sessionScript, "launch", "video"]
            .concat(root.droidcamArgs(conf, plan.mode, plan.ip, plan.port));
        root.run(argv, (text, code) => {
            if (!root.connecting) return;
            if (code !== 0) {
                root.fail("DroidCam did not start - is the DroidCam app open on the phone?");
                return;
            }
            root.sessionPid = parseInt(text) || 0;
            root.armConnectTimers();
        });
    }

    function adoptStatus(backend: string, status: var): void {
        root.backend = backend;
        root.sessionPid = status.pid;
        root.startedAt = status.started;
        root.activeMode = backend === "scrcpy" ? "scrcpy" : status.mode;
        root.activeIp = status.ip;
        root.activePort = status.port;
        if (status.device) root.device = status.device;
        root.connecting = false;
        root.active = true;
        root.lastError = "";
        if (!status.device) root.detectDevice();
        root.armWatchdog();
    }

    // Boot: whichever backend's stream the last shell left running.
    function reconcile(): void {
        root.run(["bash", root.sessionScript, "status", "scrcpy-cam"], (scrcpyText, c1) => {
            const scrcpyStatus = root.parseSessionStatus(scrcpyText);
            if (scrcpyStatus && scrcpyStatus.alive) {
                root.adoptStatus("scrcpy", scrcpyStatus);
                return;
            }
            root.run(["bash", root.sessionScript, "status", "video"], (videoText, c2) => {
                const videoStatus = root.parseSessionStatus(videoText);
                if (videoStatus && videoStatus.alive) root.adoptStatus("droidcam", videoStatus);
            });
        });
    }

    function checkSession(): void {
        root.run(["bash", root.sessionScript, "status", root.sessionFor(root.backend)], (text, code) => {
            const status = root.parseSessionStatus(text);
            if (status && status.alive) {
                if (!root.active) root.adoptStatus(root.backend, status);
                return;
            }
            const hint = root.backend === "scrcpy"
                ? "check that adb sees the phone and it runs Android 12+"
                : "check that the DroidCam app is open and in Start mode";
            if (root.active) {
                root.active = false;
                root.device = "";
                root.disarmWatchdog();
                if (!root.userStopped) root.fail("The webcam stream ended");
            } else if (root.connecting && root.connectDeadlinePassed()) {
                root.fail("Could not connect within " + Math.round(root.connectTimeoutMs / 1000) + "s - " + hint);
            } else if (root.connecting && root.backend === "scrcpy") {
                // scrcpy that refuses the camera exits within a second.
                root.fail("scrcpy stopped - " + hint);
            }
        });
    }

    function detectDevice(): void {
        if (!PhoneDeps.v4l2Ctl) return;
        root.run(["v4l2-ctl", "--list-devices"], (text, code) => {
            const found = root.parseV4l2Devices(text);
            if (found) root.device = found;
        });
    }

    function stop(): void {
        if (!root.connecting && !root.active) return;
        root.userStopped = true;
        root.disarmWatchdog();
        root.connecting = false;
        root.active = false;
        root.device = "";
        root.sessionPid = 0;
        root.run(["bash", root.sessionScript, "stop", root.sessionFor(root.backend)], null);
    }

    function toggle(): void {
        if (root.connecting || root.active) root.stop();
        else root.start();
    }

    // With DroidCam the app picks the lens and the shell only records the
    // choice; scrcpy reads it as --camera-facing at the next start.
    function flip(): void {
        const conf = Config.options.phone.webcam;
        conf.cameraFacing = conf.cameraFacing === "front" ? "back" : "front";
    }

    // DroidCam's node takes a live flip; a scrcpy stream is re-oriented at
    // its next start, since the flip is part of its capture.
    function mirror(on: bool): void {
        Config.options.phone.webcam.mirrorHorizontally = on;
        if (root.active && root.backend === "droidcam" && root.device && PhoneDeps.v4l2Ctl)
            root.run(["v4l2-ctl", "-d", root.device, "--set-ctrl=horizontal_flip=" + (on ? "1" : "0")], null);
    }

    // The preview belongs to the SESSION, not to the desktop: a player left
    // on a /dev/videoN that has stopped producing frames holds its last frame
    // on screen for ever, which is what it looks like when nothing owns it.
    // So the player is started through startPreview() - a handle, never a
    // detached spawn - and a second click while one is up is not a second
    // window.
    function openPreview(): void {
        if (root.previewRunning) return;
        const argv = root.previewCommand(root.device, PhoneDeps);
        if (argv.length === 0) {
            root.lastError = "No preview player found - install mpv";
            root.errorOccurred(root.lastError);
            return;
        }
        root.startPreview(argv);
    }

    function closePreview(): void {
        if (!root.previewRunning) return;
        root.stopPreview();
    }

    // One observer rather than a closePreview() in stop(), in checkSession()'s
    // death branch and in fail(): `active` IS the session, so every way the
    // session can end arrives here - the stop button, the watchdog finding the
    // pidfile dead, a connect that timed out, and the device disappearing,
    // which reaches it through onActiveDeviceIdChanged's own stop().
    onActiveChanged: if (!root.active) root.closePreview();
    // END phone-camera logic

    // ---- the preview player ----
    //
    // Owned rather than detached, and that IS the fix. `Quickshell.
    // execDetached` returns no handle, so nothing in the shell could stop the
    // player: ending the session left its window on screen, frozen on the last
    // frame the loopback device produced.
    //
    // The alternative - detach it and record the pid, the way the stream's own
    // session script does - buys a stop and costs a stale one. A stream is
    // stopped only by this shell, so its pid is good until it is used; a
    // player is closed by the USER at any moment, so a pid recorded when it
    // started is a number the kernel is free to hand to something else, and a
    // later stop would kill a stranger. A Process cannot address anything it
    // did not start, which is why that is the shape here and a pidfile is the
    // shape beside droidcam_session.sh.
    //
    // What it costs: the player does not outlive a shell restart the way the
    // stream deliberately does. A preview is one click to reopen; an
    // unstoppable one is the bug being fixed.
    function startPreview(argv: var): void { previewProc.exec(argv); }
    function stopPreview(): void { previewProc.running = false; }

    Process {
        id: previewProc
        // process-lifecycle: restart-safe -- no `running:` binding and no
        // respawn of any kind. The player starts only from a click through
        // openPreview() and stops only through closePreview(), so a player
        // that exits instantly (a node it refuses, a missing codec) cannot
        // become a respawn loop.
    }

    // ---- timers ----

    property real connectStartedAt: 0

    function connectDeadlinePassed(): bool {
        return Date.now() - root.connectStartedAt >= root.connectTimeoutMs;
    }

    function armConnectTimers(): void {
        root.connectStartedAt = Date.now();
        successTimer.restart();
        failTimer.restart();
    }

    function armWatchdog(): void { watchdog.restart(); }
    function disarmWatchdog(): void {
        watchdog.stop();
        successTimer.stop();
        failTimer.stop();
    }

    // droidcam-cli stays alive through connection negotiation and prints
    // transient errors; a process still alive this long in is a connection.
    Timer {
        id: successTimer
        interval: root.successAfterMs
        onTriggered: if (root.connecting) root.checkSession()
    }

    Timer {
        id: failTimer
        interval: root.connectTimeoutMs
        onTriggered: if (root.connecting) root.checkSession()
    }

    Timer {
        id: watchdog
        interval: 5000
        repeat: true
        onTriggered: {
            if (!root.active) { watchdog.stop(); return; }
            root.checkSession();
        }
    }

    // ---- the serialized command queue ----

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

    Process {
        id: cmdProc
        environment: ({ LANG: "C", LC_ALL: "C" })
        stdout: StdioCollector { id: cmdOut }
        stderr: StdioCollector {}
        onExited: (exitCode, exitStatus) => {
            const callback = root.activeCallback;
            root.activeCallback = null;
            callback?.(cmdOut.text, exitCode);
            root.pump();
        }
    }

    // A webcam left running by the previous shell is adopted, not doubled.
    Component.onCompleted: root.reconcile()

    // Belt and braces, and measured as such: planted out and re-run, the
    // player is STILL reaped when the shell exits, because Quickshell kills a
    // Process it owns rather than leaving it behind. So this line states that
    // the preview's death at shutdown is intended - it is not the mechanism
    // that produces it, and it must not be read as one. The stream is not a
    // child of this process and is untouched either way, which is what lets
    // it be re-adopted when the shell comes back.
    Component.onDestruction: root.closePreview()

    onActiveDeviceIdChanged: if (root.active || root.connecting) root.stop()
}
