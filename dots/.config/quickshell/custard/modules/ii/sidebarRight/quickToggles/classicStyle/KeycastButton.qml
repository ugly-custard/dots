import QtQuick
import qs.modules.common
import qs.modules.common.widgets
import qs.services

QuickToggleButton {
    id: root
    toggled: Config.options.osk.keycastEnable
    buttonIcon: "keyboard_keys"
    onClicked: Config.options.osk.keycastEnable = !Config.options.osk.keycastEnable

    StyledToolTip {
        text: Translation.tr("Keycast | %1").arg(Config.options.osk.keycastEnable
            ? Translation.tr("Showing recent keys")
            : Translation.tr("Click to show recent keys on screen"))
    }
}
