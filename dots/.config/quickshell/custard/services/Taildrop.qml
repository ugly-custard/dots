pragma Singleton
pragma ComponentBehavior: Bound

import Quickshell
import Quickshell.Io
import QtQuick
import qs.modules.common
import qs.modules.common.functions

/**
 * Taildrop inbox and transfers, on top of the `Tailscale` service (which owns
 * detection, the daemon socket path and the connection state).
 *
 * Incoming files are listed and fetched through tailscaled's local API over
 * its unix socket; sending goes through `tailscale file cp`. Every invocation
 * is built as an argv array; values are never spliced into a shell string.
 */
Singleton {
    id: root

    property var incomingFiles: []
    property bool receivingFiles: false
    property string activeTransferName: ""
    // Received files land beside every other download, not in a folder of
    // their own at the top of $HOME.
    readonly property string targetDir: FileUtils.trimFileProtocol(Directories.downloads) + "/Taildrop"
    readonly property string displayDir: root.targetDir.replace(Quickshell.env("HOME") ?? "", "~")

    readonly property int incomingFileCount: root.incomingFiles.length
    readonly property bool sendingFile: fileSendProc.running

    function parseIncomingFiles(text: string): var {
        try {
            const files = JSON.parse(text || "null")
            return Array.isArray(files) ? files : []
        } catch (e) {
            return []
        }
    }

    function formatBytes(bytes: var): string {
        if (bytes === undefined || bytes === null || bytes < 0) return "-"
        if (bytes === 0) return "0 B"
        const units = ["B", "KB", "MB", "GB", "TB"]
        let index = 0
        let value = bytes
        while (value >= 1024 && index < units.length - 1) {
            value /= 1024
            index++
        }
        return value.toFixed(index === 0 ? 0 : 1) + " " + units[index]
    }

    function refreshIncoming(): void {
        if (!Tailscale.enableService || !Tailscale.installed || incomingFilesProc.running) return
        incomingFilesProc.running = true
    }

    function sendFile(path: string, target: string): void {
        if (!path || !target || !Tailscale.running || fileSendProc.running) return
        root.activeTransferName = path.split("/").pop()
        fileSendProc.exec(["tailscale", "file", "cp", path, target + ":"])
        root.notify(Translation.tr("Taildrop"), Translation.tr("Sending %1...").arg(root.activeTransferName))
    }

    function receiveAll(): void {
        if (root.receivingFiles) return
        root.receivingFiles = true
        root.activeTransferName = ""
        receiveAllProc.exec([
            "bash", "-c",
            "mkdir -p -- \"$1\" && exec tailscale file get --conflict=rename --verbose \"$1\"",
            "_", root.targetDir
        ])
    }

    function receiveFile(name: string): void {
        if (!name || root.receivingFiles) return
        root.receivingFiles = true
        root.activeTransferName = name
        const url = "http://local-tailscaled.sock/localapi/v0/files/" + encodeURIComponent(name)
        receiveFileProc.exec([
            "bash", "-c",
            "set -e; d=$1; n=${2##*/}; url=$3; sock=$4; [ -n \"$n\" ]; mkdir -p -- \"$d\"; " +
                "out=\"$d/$n\"; [ ! -e \"$out\" ] || out=\"$d/$(date +%s)-$n\"; " +
                "curl -fSs --unix-socket \"$sock\" -o \"$out\" \"$url\"; " +
                "curl -fSs -X DELETE --unix-socket \"$sock\" \"$url\"",
            "_", root.targetDir, name, url, Tailscale.socketPath
        ])
    }

    function notify(summary: string, body: string): void {
        Quickshell.execDetached(["notify-send", summary, body, "-a", "Shell"])
    }

    Process {
        id: incomingFilesProc
        command: [
            "curl", "-fSs",
            "--unix-socket", Tailscale.socketPath,
            "http://local-tailscaled.sock/localapi/v0/files/"
        ]
        stdout: StdioCollector {
            id: incomingFilesOutput
        }
        onExited: (exitCode, exitStatus) => {
            root.incomingFiles = exitCode === 0
                ? root.parseIncomingFiles(incomingFilesOutput.text)
                : []
        }
    }

    Process {
        id: fileSendProc
        stderr: StdioCollector {
            id: fileSendError
        }
        onExited: (exitCode, exitStatus) => {
            root.notify(
                exitCode === 0 ? Translation.tr("File sent") : Translation.tr("File send failed"),
                exitCode === 0 ? root.activeTransferName : (fileSendError.text.trim() || root.activeTransferName)
            )
        }
    }

    Process {
        id: receiveAllProc
        stdout: StdioCollector {
            id: receiveAllOutput
        }
        stderr: StdioCollector {
            id: receiveAllError
        }
        onExited: (exitCode, exitStatus) => {
            root.receivingFiles = false
            const output = (receiveAllOutput.text + "\n" + receiveAllError.text).trim()
            root.notify(
                exitCode === 0 ? Translation.tr("Taildrop") : Translation.tr("Taildrop receive failed"),
                output || (exitCode === 0
                    ? Translation.tr("Files received into %1").arg(root.displayDir)
                    : Translation.tr("Unknown error"))
            )
            root.refreshIncoming()
        }
    }

    Process {
        id: receiveFileProc
        stderr: StdioCollector {
            id: receiveFileError
        }
        onExited: (exitCode, exitStatus) => {
            root.receivingFiles = false
            root.notify(
                exitCode === 0 ? Translation.tr("Taildrop") : Translation.tr("Taildrop receive failed"),
                exitCode === 0
                    ? Translation.tr("Received %1 into %2").arg(root.activeTransferName).arg(root.displayDir)
                    : (receiveFileError.text.trim() || Translation.tr("Failed to receive %1").arg(root.activeTransferName))
            )
            root.refreshIncoming()
        }
    }

    // Starts (and fires at once) when Tailscale detection flips `installed`.
    Timer {
        interval: 30000
        running: Tailscale.enableService && Tailscale.installed
        repeat: true
        triggeredOnStart: true
        onTriggered: root.refreshIncoming()
    }
}
