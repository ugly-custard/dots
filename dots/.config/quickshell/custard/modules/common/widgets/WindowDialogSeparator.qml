import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.widgets

// Inset with the rows it divides, like every other edge inside the sidebar.
Rectangle {
    implicitHeight: 1
    color: Appearance.colors.colOutlineVariant
    Layout.fillWidth: true
}
