pragma Singleton
pragma ComponentBehavior: Bound

import qs.modules.common
import QtQuick
import Quickshell
import Quickshell.Io

/**
 * Simple polled resource usage service with RAM, Swap, CPU and Disk usage.
 */
Singleton {
    id: root
    property real memoryTotal: 1
    property real memoryFree: 0
    property real memoryUsed: memoryTotal - memoryFree
    property real memoryUsedPercentage: memoryUsed / memoryTotal
    property real swapTotal: 1
    property real swapFree: 0
    property real swapUsed: swapTotal - swapFree
    property real swapUsedPercentage: swapTotal > 0 ? (swapUsed / swapTotal) : 0
    property real cpuUsage: 0
    property var previousCpuStats

    property string maxAvailableMemoryString: kbToGbString(ResourceUsage.memoryTotal)
    property string maxAvailableSwapString: kbToGbString(ResourceUsage.swapTotal)
    property string maxAvailableCpuString: "--"

    readonly property int historyLength: Config?.options.resources.historyLength ?? 60
    property list<real> cpuUsageHistory: []
    property list<real> memoryUsageHistory: []
    property list<real> swapUsageHistory: []

    property real cpuTemp: 0

    property var gpuReading: null
    readonly property bool gpuTempAvailable: gpuReading?.gpuTemp !== undefined
    readonly property bool gpuUsageAvailable: gpuReading?.gpuUsage !== undefined
    readonly property bool vramAvailable: gpuReading?.vramTotal !== undefined
    readonly property real gpuTemp: gpuReading?.gpuTemp ?? 0
    readonly property real gpuUsage: gpuReading?.gpuUsage ?? 0
    readonly property real vramTotal: gpuReading?.vramTotal ?? 0
    readonly property real vramUsed: gpuReading?.vramUsed ?? 0
    property real vramUsedPercentage: vramTotal > 0 ? vramUsed / vramTotal : 0

    // GPU backend resolved once at startup by gpuProbeProc: "nvidia"
    // (nvidia-smi), "amd"/"intel" (sysfs files), "" = none/pending.
    property var gpuProbe: ({ vendor: "", busy: "", temp: "", vramUsed: "", vramTotal: "", nvidiaPmPath: "" })
    readonly property string gpuVendor: gpuProbe.vendor
    // Holders that need every tick sampled (GameDetector's heuristic).
    // Bypasses the idle backoff below; never wakes a suspended card.
    property int gpuMonitoringRequests: 0
    function requestGpuMonitoring(on) {
        root.gpuMonitoringRequests = Math.max(0, root.gpuMonitoringRequests + (on ? 1 : -1));
    }
    // nvidia-smi backoff: the runtime-status gate keeps a suspended card
    // asleep, but polling an awake-but-idle card every tick holds it out of
    // D3 (each poll re-wakes it). After 3 idle readings, poll once per
    // ~12s gap so the card can autosuspend; any load snaps back.
    property int nvidiaZeroStreak: 0
    property int nvidiaBackoffCounter: 0
    readonly property int _nvidiaZeroThreshold: 3
    readonly property int _nvidiaBackoffTicks: Math.max(2, Math.ceil(
        12000 / (Config.options?.resources?.updateInterval ?? 3000)))

    property int diskTick: 0
    property int consumers: 0
    property real diskTotal: 1
    property real diskUsed: 0
    property real diskFree: 0
    property real diskUsedPercentage: diskTotal > 0 ? diskUsed / diskTotal : 0
    property list<real> diskUsageHistory: []
    property string maxAvailableDiskString: kbToGbString(diskTotal)

    property string thermalPath: ""

    Process {
        id: findThermalPathProc
        running: true
        command: ["sh", "-c", "for h in /sys/class/hwmon/hwmon*; do [ -d \"$h\" ] || continue; for l in \"$h\"/temp*_label; do [ -f \"$l\" ] || continue; if grep -qE 'Package id 0|Tctl|Tdie' \"$l\" 2>/dev/null; then inp=\"${l%_label}_input\"; [ -f \"$inp\" ] && echo \"$inp\" && exit 0; fi; done; done; for z in /sys/class/thermal/thermal_zone*; do [ -d \"$z\" ] || continue; type=$(cat \"$z/type\" 2>/dev/null); case \"$type\" in x86_pkg_temp|cpu*|TCPU) [ -f \"$z/temp\" ] && echo \"$z/temp\" && exit 0;; esac; done; for t in /sys/class/hwmon/hwmon*/temp1_input /sys/class/thermal/thermal_zone0/temp; do [ -f \"$t\" ] && echo \"$t\" && exit 0; done"]
        stdout: StdioCollector {
            onStreamFinished: {
                const foundPath = text.trim();
                if (foundPath.length > 0) {
                    root.thermalPath = foundPath;
                    fileTemp.reload();
                }
            }
        }
    }

    FileView {
        id: fileTemp
        path: root.thermalPath
        printErrors: false
        onLoaded: {
            const raw = parseFloat(fileTemp.text().trim());
            if (!isNaN(raw) && raw > 0) {
                root.cpuTemp = raw > 200 ? Math.round(raw / 100) / 10 : raw;
            }
        }
    }

    Process {
        id: tempProcFallback
        command: ["bash", "-c", "sensors 2>/dev/null | grep -E 'Package id 0|Tctl|Tdie' | grep -oP '\\+\\K[0-9.]+(?=°C)' | head -1"]
        stdout: StdioCollector {
            onStreamFinished: {
                const parsed = parseFloat(text.trim());
                if (!isNaN(parsed) && parsed > 0) {
                    root.cpuTemp = parsed;
                }
            }
        }
    }

    Process {
        id: diskProc
        command: ["df", "-k", "/"]
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = text.trim().split("\n");
                if (lines.length >= 2) {
                    const parts = lines[1].trim().split(/\s+/).map(Number);
                    if (parts.length >= 4) {
                        root.diskTotal = parts[1];
                        root.diskUsed  = parts[2];
                        root.diskFree  = parts[3];
                    }
                }
            }
        }
    }

    function kbToGbString(kb) {
        return (kb / (1024 * 1024)).toFixed(1) + " GB"
    }

    function updateMemoryUsageHistory() {
        memoryUsageHistory = [...memoryUsageHistory, memoryUsedPercentage]
        if (memoryUsageHistory.length > historyLength) memoryUsageHistory.shift()
    }
    function updateSwapUsageHistory() {
        swapUsageHistory = [...swapUsageHistory, swapUsedPercentage]
        if (swapUsageHistory.length > historyLength) swapUsageHistory.shift()
    }
    function updateCpuUsageHistory() {
        cpuUsageHistory = [...cpuUsageHistory, cpuUsage]
        if (cpuUsageHistory.length > historyLength) cpuUsageHistory.shift()
    }
    function updateDiskUsageHistory() {
        diskUsageHistory = [...diskUsageHistory, diskUsedPercentage]
        if (diskUsageHistory.length > historyLength) diskUsageHistory.shift()
    }
    function updateHistories() {
        updateMemoryUsageHistory()
        updateSwapUsageHistory()
        updateCpuUsageHistory()
        updateDiskUsageHistory()
    }

    Timer {
        interval: 1
        running: root.consumers > 0
        repeat: true
        onTriggered: {
            fileMeminfo.reload()
            fileStat.reload()

            if (root.thermalPath.length > 0) {
                fileTemp.reload()
                const raw = parseFloat(fileTemp.text().trim())
                if (!isNaN(raw) && raw > 0) {
                    root.cpuTemp = raw > 200 ? Math.round(raw / 100) / 10 : raw
                }
            } else if (!findThermalPathProc.running) {
                tempProcFallback.running = false
                tempProcFallback.running = true
            }

            if (root.diskTick % 10 === 0) {
                diskProc.running = false
                diskProc.running = true
            }
            root.diskTick++

            const textMeminfo = fileMeminfo.text()
            memoryTotal = Number(textMeminfo.match(/MemTotal: *(\d+)/)?.[1] ?? 1)
            memoryFree  = Number(textMeminfo.match(/MemAvailable: *(\d+)/)?.[1] ?? 0)
            swapTotal   = Number(textMeminfo.match(/SwapTotal: *(\d+)/)?.[1] ?? 1)
            swapFree    = Number(textMeminfo.match(/SwapFree: *(\d+)/)?.[1] ?? 0)

            const textStat = fileStat.text()
            const cpuLine  = textStat.match(/^cpu\s+(\d+)\s+(\d+)\s+(\d+)\s+(\d+)\s+(\d+)\s+(\d+)\s+(\d+)/)
            if (cpuLine) {
                const stats = cpuLine.slice(1).map(Number)
                const total = stats.reduce((a, b) => a + b, 0)
                const idle  = stats[3]
                if (previousCpuStats) {
                    const totalDiff = total - previousCpuStats.total
                    const idleDiff  = idle  - previousCpuStats.idle
                    cpuUsage = totalDiff > 0 ? (1 - idleDiff / totalDiff) : 0
                }
                previousCpuStats = { total, idle }
            }

            root.updateHistories()
            interval = Config.options?.resources?.updateInterval ?? 3000
        }
    }

    FileView { id: fileMeminfo; path: "/proc/meminfo" }
    FileView { id: fileStat;    path: "/proc/stat" }

    // One startup spawn resolves the GPU backend's files. Nvidia only when a
    // real 0x10de display device is on the bus (nvidia-smi alone also exists
    // on CUDA boxes with an AMD display GPU); otherwise the first drm card
    // with a busy, temperature or VRAM reading.
    Process {
        id: gpuProbeProc
        running: true
        command: ["bash", "-c", `
            if command -v nvidia-smi >/dev/null 2>&1; then
                for d in /sys/bus/pci/devices/*; do
                    [ "$(cat "$d/vendor" 2>/dev/null)" = 0x10de ] || continue
                    case "$(cat "$d/class" 2>/dev/null)" in
                        0x0300*|0x0302*)
                            pm=-
                            [ -e "$d/power/runtime_status" ] && pm="$d/power/runtime_status"
                            echo "gpu nvidia pm=$pm"
                            exit 0;;
                    esac
                done
            fi
            for d in /sys/class/drm/card*/device; do
                [ -d "$d" ] || continue
                busy="$d/gpu_busy_percent"; [ -e "$busy" ] || busy=-
                t=$(ls "$d"/hwmon/hwmon*/temp1_input 2>/dev/null | head -1); [ -n "$t" ] || t=-
                vu="$d/mem_info_vram_used";  [ -e "$vu" ] || vu=-
                vt="$d/mem_info_vram_total"; [ -e "$vt" ] || vt=-
                if [ "$busy" != - ] || [ "$t" != - ] || { [ "$vu" != - ] && [ "$vt" != - ]; }; then
                    vendor=amd; [ "$busy" = - ] && vendor=intel
                    echo "gpu $vendor busy=$busy temp=$t vramu=$vu vramt=$vt"
                    exit 0
                fi
            done
            echo "gpu none"
        `]
        stdout: StdioCollector {
            onStreamFinished: root.gpuProbe = root.parseGpuProbe(text)
        }
    }

    Process {
        id: gpuProc
        command: ["bash", "-c", "nvidia-smi --query-gpu=temperature.gpu,utilization.gpu,memory.used,memory.total --format=csv,noheader,nounits 2>/dev/null | head -1"]
        stdout: StdioCollector {
            onStreamFinished: {
                root.gpuReading = root.parseNvidiaSmi(text);
                if (root.gpuReading?.gpuUsage === 0) root.nvidiaZeroStreak++;
                else { root.nvidiaZeroStreak = 0; root.nvidiaBackoffCounter = 0; }
            }
        }
    }

    // Empty path = "no such file here": FileView emits nothing, reload no-ops.
    FileView { id: fileGpuPm;    path: root.gpuProbe.nvidiaPmPath }
    FileView { id: fileGpuBusy;  path: root.gpuProbe.busy }
    FileView { id: fileGpuTemp;  path: root.gpuProbe.temp }
    FileView { id: fileGpuVramU; path: root.gpuProbe.vramUsed }
    FileView { id: fileGpuVramT; path: root.gpuProbe.vramTotal }

    Timer {
        interval: Config.options?.resources?.updateInterval ?? 3000
        running: root.consumers > 0 || root.gpuMonitoringRequests > 0
        repeat: true
        triggeredOnStart: true
        onTriggered: {
            if (root.gpuVendor === "nvidia") {
                // nvidia-smi wakes a runtime-suspended dGPU: poll only while
                // already awake; suspended means everything reads 0.
                fileGpuPm.reload();
                if (root.nvidiaShouldPoll(fileGpuPm.text())) {
                    if (root.nvidiaDueForPoll()) { gpuProc.running = false; gpuProc.running = true; }
                } else {
                    root.gpuReading = null;
                    root.nvidiaBackoffCounter = 0;
                }
            } else if (root.gpuVendor === "amd" || root.gpuVendor === "intel") {
                fileGpuBusy.reload(); fileGpuTemp.reload(); fileGpuVramU.reload(); fileGpuVramT.reload();
                root.gpuReading = root.parseAmdSysfs(fileGpuBusy.text(), fileGpuTemp.text(), fileGpuVramU.text(), fileGpuVramT.text());
            }
        }
    }

    // "gpu nvidia pm=<path|->" / "gpu amd|intel busy=.. temp=.. vramu=.. vramt=.."
    // / "gpu none". "-" resolves to "" (no file).
    function parseGpuProbe(text) {
        const result = { vendor: "", busy: "", temp: "", vramUsed: "", vramTotal: "", nvidiaPmPath: "" };
        for (const line of String(text).split("\n")) {
            const parts = line.trim().split(/\s+/);
            if (parts[0] !== "gpu" || parts.length < 2 || parts[1] === "none") continue;
            result.vendor = parts[1];
            for (const kv of parts.slice(2)) {
                const eq = kv.indexOf("=");
                if (eq < 1) continue;
                const path = kv.slice(eq + 1) === "-" ? "" : kv.slice(eq + 1);
                const key = kv.slice(0, eq);
                if (key === "pm") result.nvidiaPmPath = path;
                else if (key === "busy") result.busy = path;
                else if (key === "temp") result.temp = path;
                else if (key === "vramu") result.vramUsed = path;
                else if (key === "vramt") result.vramTotal = path;
            }
        }
        return result;
    }

    // "temp°C, util%, usedMiB, totalMiB" -> units matching /proc/meminfo (KB, 0..1).
    function parseNvidiaSmi(text) {
        const parts = text.trim().split(",").map(s => parseFloat(s.trim()));
        if (parts.length < 4) return null;
        return gpuSample(parts[0], parts[1], parts[2] * 1024, parts[3] * 1024);
    }

    function parseAmdSysfs(busyText, tempText, vramUsedText, vramTotalText) {
        return gpuSample(parseFloat(tempText) / 1000, parseFloat(busyText),
                         parseFloat(vramUsedText) / 1024, parseFloat(vramTotalText) / 1024);
    }

    // Omit unavailable metrics so an idle GPU remains distinguishable from a missing sensor.
    function gpuSample(temp, busy, used, total) {
        const sample = {};
        if (Number.isFinite(temp)) sample.gpuTemp = temp;
        if (busy >= 0 && busy <= 100) sample.gpuUsage = busy / 100;
        if (used >= 0 && used <= total && total > 0 && Number.isFinite(total)) {
            sample.vramUsed = used;
            sample.vramTotal = total;
        }
        return Object.keys(sample).length ? sample : null;
    }

    function nvidiaShouldPoll(runtimeStatusText) {
        const status = String(runtimeStatusText).trim();
        return status !== "suspended" && status !== "suspending";
    }

    function nvidiaDueForPoll() {
        if (root.gpuMonitoringRequests > 0) return true;
        if (root.nvidiaZeroStreak < root._nvidiaZeroThreshold) return true;
        if (root.nvidiaBackoffCounter >= root._nvidiaBackoffTicks - 1) {
            root.nvidiaBackoffCounter = 0;
            return true;
        }
        root.nvidiaBackoffCounter++;
        return false;
    }

    Process {
        id: findCpuMaxFreqProc
        environment: ({ LANG: "C", LC_ALL: "C" })
        command: ["bash", "-c", "lscpu | grep 'CPU max MHz' | awk '{print $4}'"]
        running: true
        stdout: StdioCollector {
            id: outputCollector
            onStreamFinished: {
                root.maxAvailableCpuString = (parseFloat(outputCollector.text) / 1000).toFixed(0) + " GHz"
            }
        }
    }
}
