import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland
import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets

RowLayout {
    id: diOsdRoot
    required property Item di
    anchors {
        fill: parent
        leftMargin: root.isMaterial ? 0 : 4
        rightMargin: 10
    }
    spacing: 6

    readonly property var focusedScreen: WM.compositor === "hyprland"
        ? Quickshell.screens.find(s => s.name === Hyprland.focusedMonitor?.name)
        : Quickshell.screens.find(s => s.name === WM.focusedMonitor?.name)
    readonly property var brightnessMonitor: Brightness.getMonitorForScreen(focusedScreen)

    MaterialShapeWrappedMaterialSymbol {
        Layout.alignment: Qt.AlignVCenter
        wrappedShape: MaterialShape.Shape.Cookie12Sided
        color: Appearance.colors.colPrimary
        colSymbol: Appearance.colors.colOnPrimary
        text: root.iconForProviderId("osd")
        iconSize: root.isMaterial ? 20 : 16
        fill: 1
        padding: 4
    }

    StyledText {
        Layout.fillWidth: true
        Layout.alignment: Qt.AlignVCenter
        horizontalAlignment: Text.AlignRight
        elide: Text.ElideRight
        text: {
            switch (GlobalStates.osdIndicatorType) {
                case "brightness": return `${Math.round((brightnessMonitor?.brightness ?? 0.5) * 100)}`
                case "gamma":      return `${Math.round((Hyprsunset.gamma ?? 50))}`
                case "keyboardLayout": return HyprlandXkb.currentLayoutCode
                case "audioOutput": return Audio.sink ? Audio.friendlyDeviceName(Audio.sink) : ""
                case "audioInput":  return Audio.source ? Audio.friendlyDeviceName(Audio.source) : ""
                case "capsLock":    return KeyboardLocks.capsLockOn ? Translation.tr("On") : Translation.tr("Off")
                case "numLock":     return KeyboardLocks.numLockOn ? Translation.tr("On") : Translation.tr("Off")
                default:           return `${Math.round((Audio.sink?.audio?.volume ?? 0) * 100)}`
            }
        }
        font.pixelSize: root.isMaterial ? Appearance.font.pixelSize.normal : Appearance.font.pixelSize.small
        font.features: { "tnum": 1 }
        color: Appearance.colors.colOnLayer0
    }
}