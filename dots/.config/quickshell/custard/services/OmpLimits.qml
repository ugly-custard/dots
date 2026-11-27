pragma Singleton
import qs.modules.common
import QtQuick
import Quickshell
import Quickshell.Io

/**
 * Provider usage limits from `omp usage --json`: the providers' own numbers for
 * every account omp is logged into, instead of estimating from session logs.
 */
Singleton {
    id: root

    // Popup order; anything omp reports beyond these follows them.
    readonly property var order: ["anthropic", "openai-codex", "github-copilot"]
    readonly property var names: ({ "anthropic": "Claude", "openai-codex": "Codex", "github-copilot": "Copilot", "google-gemini-cli": "Gemini" })

    // [{ provider, limits: [{ label, used (0..1), resetsAt (ms), durationMs }] }]: Claude, Codex,
    // Copilot, then the rest; each provider's shortest window first.
    property var reports: []
    readonly property var popupReports: root.reports.filter(r => !Config.options.bar.aiUsage.popupHidden.includes(r.provider))

    function setPopupShown(provider, shown) {
        const hidden = Array.from(Config.options.bar.aiUsage.popupHidden).filter(p => p !== provider);
        if (!shown) hidden.push(provider);
        Config.options.bar.aiUsage.popupHidden = hidden;
    }

    function rank(provider) {
        const i = root.order.indexOf(provider);
        return i < 0 ? root.order.length : i;
    }

    function report(provider) {
        return root.reports.find(r => r.provider === provider) ?? null;
    }

    // `force` drops omp's cached reports first, so the providers are asked again.
    function refresh(force) {
        if (usageProc.running) return;
        usageProc.command = force ? ["sh", "-c", "omp usage invalidate >/dev/null 2>&1; exec omp usage --json"] : ["omp", "usage", "--json"];
        usageProc.running = true;
    }

    Timer {
        // omp caches reports itself; this only bounds how stale the bar can get.
        interval: Config.options.bar.aiUsage.updateInterval * 1000
        repeat: true
        running: Config.ready
        triggeredOnStart: true
        onTriggered: root.refresh(false)
    }

    Process {
        id: usageProc
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    root.reports = JSON.parse(text).reports
                        .filter(r => r.limits?.length)
                        .sort((a, b) => root.rank(a.provider) - root.rank(b.provider))
                        .map(r => ({
                            provider: r.provider,
                            limits: r.limits
                                .slice()
                                .sort((a, b) => (a.window?.durationMs ?? Infinity) - (b.window?.durationMs ?? Infinity))
                                .map(l => ({ label: l.label, used: l.amount?.usedFraction ?? 0, resetsAt: l.window?.resetsAt ?? 0, durationMs: l.window?.durationMs ?? 0 }))
                        }));
                } catch (e) {
                    root.reports = [];
                }
            }
        }
    }
}
