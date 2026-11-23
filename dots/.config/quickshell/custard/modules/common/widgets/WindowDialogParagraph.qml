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
    text: "Some body content"
    color: Appearance.colors.colOnSurfaceVariant
    font.pixelSize: Appearance.font.pixelSize.small
    wrapMode: Text.Wrap
}
