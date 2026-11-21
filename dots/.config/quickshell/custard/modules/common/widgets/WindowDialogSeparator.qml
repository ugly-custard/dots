import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.widgets

Rectangle {
    // Runs the card's full width by cancelling the padding the dialog's content
    // column publishes; outside a dialog it stops at the content box.
    readonly property real cardBleed: parent?.contentPadding ?? 0

    implicitHeight: 1
    color: Appearance.colors.colOutline
    Layout.fillWidth: true
    Layout.leftMargin: -cardBleed
    Layout.rightMargin: -cardBleed
    Layout.topMargin: -8
    Layout.bottomMargin: -8
}
