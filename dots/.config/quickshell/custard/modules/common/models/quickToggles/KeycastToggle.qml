import QtQuick
import qs.services
import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.widgets

QuickToggleModel {
    name: Translation.tr("Keycast")
    statusText: toggled ? Translation.tr("Showing keys") : Translation.tr("Hidden")
    toggled: Config.options.osk.keycastEnable
    icon: "keyboard_keys"
    mainAction: () => { Config.options.osk.keycastEnable = !Config.options.osk.keycastEnable; }
    tooltipText: Translation.tr("Keycast | Show recent keys on screen (for streams)")
}
