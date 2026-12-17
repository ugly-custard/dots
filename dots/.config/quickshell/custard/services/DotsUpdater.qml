pragma Singleton

import qs
import QtQuick
import Quickshell

Singleton {
    id: root

    function runSystemUpdate() {
        Quickshell.execDetached([
            "kitty", "--hold",
            "fish", "-i", "-l", "-c",
            "if type -q yay; yay -Syu --combinedupgrade=false; else if type -q paru; paru -Syu; else; sudo pacman -Syu; end"
        ])
        Qt.callLater(() => GlobalStates.settingsOpen = false)
    }

    // extra/quickshell is a prebuilt binary: paru --rebuild can't source-build it,
    // so build Arch's packaging-repo PKGBUILD locally against the installed Qt.
    function runRebuildQuickshell() {
        const rebuildScript = `
            set -e
            T=$(mktemp -d)
            trap 'rm -rf "$T"' EXIT
            git clone --depth=1 https://gitlab.archlinux.org/archlinux/packaging/packages/quickshell.git "$T/quickshell"
            cd "$T/quickshell"
            makepkg -si
            pkill -x qs 2>/dev/null || pkill -x quickshell 2>/dev/null || true
            sleep 0.5
            setsid qs -c custard >/tmp/qs.log 2>&1 < /dev/null &
            disown
        `

        Quickshell.execDetached(["kitty", "--hold", "bash", "-c", rebuildScript])
        Qt.callLater(() => GlobalStates.settingsOpen = false)
    }

    function runUpdateDots() {
        const updateScript = `
            set -e
            DIR="$HOME/.config/quickshell"

            rm -rf "$DIR/end4-pC-tmp"
            git clone https://github.com/pctrade/end4-pC.git "$DIR/end4-pC-tmp"

            rm -rf "$DIR/end4-pC-old"
            [ -d "$DIR/end4-pC" ] && mv "$DIR/end4-pC" "$DIR/end4-pC-old"
            mv "$DIR/end4-pC-tmp" "$DIR/end4-pC"

            killall qs 2>/dev/null || true
            sleep 0.5
            setsid qs -c end4-pC >/tmp/qs.log 2>&1 < /dev/null &
            disown

            rm -rf "$DIR/end4-pC-old"
        `

        Quickshell.execDetached(["kitty", "--hold", "bash", "-c", updateScript])
        Qt.callLater(() => GlobalStates.settingsOpen = false)
    }
}
