import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import QtQuick
import QtQuick.Layouts
import Quickshell.Bluetooth
import Quickshell

WindowDialog {
    id: root
    backgroundHeight: 600
    readonly property var adapter: Bluetooth.defaultAdapter

    WindowDialogTitle {
        text: Translation.tr("Bluetooth devices")
    }
    WindowDialogSeparator {
        visible: !(root.adapter?.discovering ?? false)
    }
    StyledIndeterminateProgressBar {
        visible: root.adapter?.discovering ?? false
        Layout.fillWidth: true
    }
    StyledListView {
        id: devicesView
        Layout.fillHeight: true
        Layout.fillWidth: true

        clip: true
        spacing: 4
        animateAppearance: false

        model: ScriptModel {
            values: BluetoothStatus.friendlyDeviceList
        }
        delegate: BluetoothDeviceItem {
            required property BluetoothDevice modelData
            device: modelData
            anchors {
                left: parent?.left
                right: parent?.right
            }
        }

        PagePlaceholder {
            shown: devicesView.count === 0
            icon: !(root.adapter?.enabled ?? false) ? "bluetooth_disabled" : "bluetooth_searching"
            title: !root.adapter ? Translation.tr("No Bluetooth adapter")
                : !root.adapter.enabled ? Translation.tr("Bluetooth is off")
                : root.adapter.discovering ? Translation.tr("Looking for devices")
                : Translation.tr("No devices found")
            shape: MaterialShape.Shape.Cookie7Sided
        }
    }
    WindowDialogSeparator {}
    WindowDialogButtonRow {
        DialogButton {
            buttonText: Translation.tr("Details")
            onClicked: {
                Quickshell.execDetached(["bash", "-c", `${Config.options.apps.bluetooth}`]);
                GlobalStates.sidebarRightOpen = false;
            }
        }

        Item {
            Layout.fillWidth: true
        }

        DialogButton {
            confirm: true
            buttonText: Translation.tr("Done")
            onClicked: root.dismiss()
        }
    }
}
