pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.modules.common
import qs.modules.common.models.hyprland
import qs.services

// Game signals: launcher classes (steam_app_*, gamescope, heroic/lutris/
// bottles, minecraft/prism), fullscreen .exe, Game-category desktop
// entries, user-listed classes — instant. Fallback heuristic: a focused
// fullscreen window sustaining >=45% GPU for 20s is promoted until it
// closes or leaves fullscreen; the hold stops a fullscreen video spike
// from promoting. gameFocused drops 5s after focus leaves so alt-tabbing
// does not toggle autoGameMode off. With autoGameMode on, gameFocused
// drives HyprlandConfig game mode (same options as the manual Game toggle).
Singleton {
    id: root

    readonly property var settings: Config.options.gameDetector
    readonly property bool enabled: root.settings?.enable ?? true
    readonly property bool autoGameMode: root.settings?.autoGameMode ?? false
    readonly property bool useGpuHeuristic: root.settings?.useGpuHeuristic ?? true
    readonly property bool gpuEnabled: root.enabled && root.useGpuHeuristic

    readonly property var launcherRegexes: [
        /^steam_app_\d+$/i,
        /^gamescope/i,
        /^(heroic|lutris|bottles|net\.lutris\.)/i,
        /^(minecraft|prism)/i,
    ]
    readonly property var wineRegex: /\.exe$/i
    // Plain names match exactly (case-insensitive); entries containing regex
    // metacharacters are taken as regexes. Invalid patterns are dropped.
    readonly property var extraRegexes: (root.settings?.extraClasses ?? [])
        .map(entry => {
            const s = String(entry || "").trim();
            if (!s.length) return null;
            try {
                return /[\\^$.*+?()\[\]{}|]/.test(s)
                    ? new RegExp(s, "i")
                    : new RegExp("^" + s.replace(/[.*+?^${}()|[\]\\]/g, "\\$&") + "$", "i");
            } catch (e) { return null; }
        }).filter(rx => rx !== null)

    property var categoryCache: ({})
    function isGameByDesktopEntry(cls) {
        if (!cls) return false;
        const cached = root.categoryCache[cls];
        if (cached !== undefined) return cached;
        let verdict = false;
        try {
            const entry = DesktopEntries.heuristicLookup(cls);
            verdict = Array.from(entry?.categories ?? []).indexOf("Game") !== -1;
        } catch (e) { verdict = false; }
        root.categoryCache[cls] = verdict;
        return verdict;
    }

    function isGame(win) {
        if (!root.enabled || !win) return false;
        const initial = String(win.initialClass || "");
        const current = String(win["class"] || "");
        for (const rx of root.launcherRegexes) {
            if (rx.test(initial) || rx.test(current)) return true;
        }
        if ((win.fullscreen ?? 0) >= 2 && (root.wineRegex.test(initial) || root.wineRegex.test(current)))
            return true;
        for (const rx of root.extraRegexes) {
            if (rx.test(initial) || rx.test(current)) return true;
        }
        return root.isGameByDesktopEntry(current) || root.isGameByDesktopEntry(initial);
    }

    readonly property var focusedWindow: HyprlandData.clientForToplevel(ToplevelManager.activeToplevel)
    readonly property string focusedAddress: root.focusedWindow?.address ?? ""
    readonly property bool focusedFullscreen: (root.focusedWindow?.fullscreen ?? 0) >= 2

    readonly property var classMatches: {
        const out = [];
        for (const w of (HyprlandData.windowList ?? [])) {
            if (root.isGame(w)) out.push({ address: w.address });
        }
        return out;
    }

    // Signal 4: promoted after the hold, cleared when the window closes or
    // leaves fullscreen.
    readonly property int gpuPercent: Math.round(ResourceUsage.gpuUsage * 100)
    readonly property bool gpuRequested: root.gpuEnabled && root.focusedFullscreen
        && root.focusedAddress.length > 0 && !root.rawFocused
    onGpuRequestedChanged: ResourceUsage.requestGpuMonitoring(root.gpuRequested)

    readonly property string gpuCandidate: root.gpuRequested && root.gpuPercent >= 45
        ? root.focusedAddress : ""
    onGpuCandidateChanged: {
        if (root.gpuCandidate) gpuHold.restart();
        else gpuHold.stop();
    }
    property string gpuGameAddress: ""
    readonly property var gpuGameWindow: root.gpuGameAddress
        ? (HyprlandData.windowByAddress[root.gpuGameAddress] ?? null) : null
    readonly property bool gpuGameStillValid: root.gpuEnabled && root.gpuGameWindow !== null
        && (root.gpuGameWindow.fullscreen ?? 0) >= 2
    onGpuGameStillValidChanged: {
        if (!root.gpuGameStillValid) root.gpuGameAddress = "";
    }

    Timer {
        id: gpuHold
        interval: 20000
        repeat: false
        onTriggered: {
            if (!root.gpuCandidate) return;
            root.gpuGameAddress = root.gpuCandidate;
        }
    }

    // Class matches plus the promoted GPU window, if any.
    readonly property var matches: {
        const list = root.classMatches.slice();
        if (root.gpuGameAddress && root.gpuGameStillValid
            && !list.some(m => m.address === root.gpuGameAddress))
            list.push({ address: root.gpuGameAddress });
        return list;
    }
    readonly property bool rawFocused: root.matches.some(m => m.address === root.focusedAddress)

    property bool gameFocused: false

    onRawFocusedChanged: {
        if (root.rawFocused) { focusedOff.stop(); root.gameFocused = true; }
        else focusedOff.restart();
    }
    Timer {
        id: focusedOff
        interval: 5000
        repeat: false
        onTriggered: { if (!root.rawFocused) root.gameFocused = false; }
    }

    // Optional actor: drive HyprlandConfig game mode with focus.
    readonly property var gameModeOptions: ({
        "animations:enabled": 0,
        "decoration:shadow:enabled": 0,
        "decoration:blur:enabled": 0,
        "general:gaps_in": 0,
        "general:gaps_out": 0,
        "general:border_size": 1,
        "decoration:rounding": 0,
        "general:allow_tearing": 1,
    })
    readonly property bool wantsGameMode: root.enabled && root.autoGameMode && root.gameFocused
    property bool appliedGameMode: false
    onWantsGameModeChanged: {
        if (!root.wantsGameMode && root.appliedGameMode) {
            root.appliedGameMode = false;
            HyprlandConfig.resetMany(Object.keys(root.gameModeOptions));
        }
    }

    // Use the manual toggle's indicator once per focus session. Never take
    // ownership of an existing manual mode or reapply after a manual change.
    LazyLoader {
        active: root.wantsGameMode
        component: HyprlandConfigOption {
            id: animations
            key: "animations:enabled"
            property bool checked: false
            onValueChanged: {
                if (animations.checked || !root.wantsGameMode) return;
                animations.checked = true;
                if (!animations.value) return;
                HyprlandConfig.setMany(root.gameModeOptions);
                root.appliedGameMode = true;
            }
        }
    }

    Component.onCompleted: {
        root.gameFocused = root.rawFocused;
        ResourceUsage.requestGpuMonitoring(root.gpuRequested);
    }
}
