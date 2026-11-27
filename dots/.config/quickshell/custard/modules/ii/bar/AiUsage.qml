import qs.modules.common
import qs.modules.common.widgets
import qs.services
import QtQuick
import QtQuick.Layouts

MouseArea {
    id: root
    property color contentColor: Appearance.colors.colOnLayer1
    property bool contentColorOverridden: false
    property bool vertical: false

    readonly property var icons: ({ "anthropic": "claude-symbolic", "openai-codex": "openai-symbolic" })
    // Each provider's shortest window, for the providers switched on in settings.
    readonly property var shown: [
        Config.options.bar.aiUsage.claudeEnabled ? OmpLimits.report("anthropic") : null,
        Config.options.bar.aiUsage.codexEnabled ? OmpLimits.report("openai-codex") : null
    ].filter(Boolean)

    // Sized from the data, not `visible`: an ancestor hiding a zero-width widget
    // would otherwise keep it hidden for good.
    readonly property bool hasData: shown.length > 0
    visible: hasData
    implicitWidth: !hasData ? 0 : (vertical ? Appearance.sizes.verticalBarWidth : content.implicitWidth + 12)
    implicitHeight: !hasData ? 0 : (vertical ? content.implicitHeight + 10 : Appearance.sizes.barHeight)
    hoverEnabled: !Config.options.bar.tooltips.clickToShow
    // With click-to-show tooltips a click opens the popup instead.
    onClicked: if (!Config.options.bar.tooltips.clickToShow) OmpLimits.refresh(true)

    // Same thresholds as the popup's cards.
    function usageColor(v) {
        if (v > 0.9) return Appearance.colors.colError;
        if (v > 0.6) return Appearance.m3colors.m3tertiary;
        return root.contentColor;
    }

    GridLayout {
        id: content
        anchors.centerIn: parent
        columns: root.vertical ? 1 : root.shown.length
        columnSpacing: 10
        rowSpacing: 5

        Repeater {
            model: root.shown
            delegate: GridLayout {
                required property var modelData
                columns: root.vertical ? 1 : 2
                columnSpacing: 5
                rowSpacing: 2

                CustomIcon {
                    Layout.alignment: Qt.AlignCenter
                    width: 15
                    height: 15
                    source: root.icons[modelData.provider]
                    colorize: true
                    color: root.contentColor
                }
                StyledText {
                    Layout.alignment: Qt.AlignCenter
                    text: `${Math.round(modelData.limits[0].used * 100)}%`
                    font.pixelSize: root.vertical ? Appearance.font.pixelSize.smaller : Appearance.font.pixelSize.small
                    color: root.usageColor(modelData.limits[0].used)
                }
            }
        }
    }

    AiUsagePopup {
        hoverTarget: root
    }
}
