import qs.modules.common
import qs.modules.common.widgets
import qs.services
import QtQuick

// One column per provider, one card per limit, styled like the resources popup.
StyledPopup {
    id: root

    function formatReset(resetsAt) {
        if (resetsAt <= 0) return "";
        const minutes = Math.max(0, Math.floor((resetsAt - Date.now()) / 60000));
        const d = Math.floor(minutes / 1440), h = Math.floor(minutes % 1440 / 60), m = minutes % 60;
        return Translation.tr("Resets in %1").arg(d > 0 ? `${d}d ${h}h` : h > 0 ? `${h}h ${m}m` : `${m}m`);
    }

    function windowIcon(durationMs) {
        const h = durationMs / 3600000;
        if (h > 0 && h <= 24) return "timer";
        if (h > 0 && h <= 24 * 7) return "date_range";
        return "calendar_month";
    }

    readonly property var logos: ({ "anthropic": "claude-symbolic.svg", "openai-codex": "openai-symbolic.svg", "github-copilot": "github-symbolic.svg", "google-gemini-cli": "google-gemini-symbolic.svg" })
    Row {
        spacing: 5

        Repeater {
            model: OmpLimits.popupReports
            delegate: Column {
                id: provider
                required property var modelData
                readonly property string name: OmpLimits.names[modelData.provider] ?? modelData.provider
                spacing: 5

                Row {
                    leftPadding: 4
                    spacing: 6

                    CustomIcon {
                        anchors.verticalCenter: parent.verticalCenter
                        width: 16
                        height: 16
                        source: root.logos[provider.modelData.provider] ?? ""
                        visible: source !== ""
                        colorize: true
                        color: Appearance.colors.colOnSurfaceVariant
                    }

                    StyledText {
                        anchors.verticalCenter: parent.verticalCenter
                        text: provider.name
                        font.pixelSize: Appearance.font.pixelSize.small
                        font.weight: Font.Medium
                        color: Appearance.colors.colOnSurfaceVariant
                    }
                }

                Repeater {
                    model: provider.modelData.limits
                    delegate: ResourceCard {
                        required property var modelData
                        // omp prefixes some labels with the provider ("Claude 5 Hour").
                        label: modelData.label.replace(provider.name, "").trim()
                        iconText: root.windowIcon(modelData.durationMs)
                        iconShape: MaterialShape.Shape.Cookie4Sided
                        value: modelData.used
                        sublabel: root.formatReset(modelData.resetsAt)
                    }
                }
            }
        }
    }
}
