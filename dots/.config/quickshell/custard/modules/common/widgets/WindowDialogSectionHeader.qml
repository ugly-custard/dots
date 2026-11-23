import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.widgets

StyledText {
    // DialogListItem's horizontal padding, so dialog text lines up with row text.
    Layout.leftMargin: 12
    Layout.rightMargin: 12
    text: "Section"
    font {
        family: Appearance.font.family.title
        pixelSize: Appearance.font.pixelSize.large
        variableAxes: Appearance.font.variableAxes.title
    }
}
