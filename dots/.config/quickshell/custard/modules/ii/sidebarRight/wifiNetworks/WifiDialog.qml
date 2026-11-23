import qs
import qs.services
import qs.services.network
import qs.modules.common
import qs.modules.common.widgets
import QtQuick
import QtQuick.Layouts
import Quickshell

WindowDialog {
    id: root
    backgroundHeight: 600

    WindowDialogTitle {
        text: Translation.tr("Connect to Wi-Fi")
    }
    WindowDialogSeparator {
        visible: !Network.wifiScanning
    }
    StyledIndeterminateProgressBar {
        visible: Network.wifiScanning
        Layout.fillWidth: true
    }
    ListView {
        id: networksView
        Layout.fillHeight: true
        Layout.fillWidth: true

        clip: true
        spacing: 4

        model: ScriptModel {
            values: Network.friendlyWifiNetworks
        }

        TouchpadScrollArea { flickable: networksView }

        delegate: WifiNetworkItem {
            required property WifiAccessPoint modelData
            wifiNetwork: modelData
            width: ListView.view.width
        }

        PagePlaceholder {
            shown: networksView.count === 0
            icon: Network.wifiEnabled ? "wifi_find" : "wifi_off"
            title: !Network.wifiEnabled ? Translation.tr("Wi-Fi is off")
                : Network.wifiScanning ? Translation.tr("Looking for networks")
                : Translation.tr("No networks found")
            shape: MaterialShape.Shape.Cookie7Sided
        }
    }
    WindowDialogSeparator {}
    WindowDialogButtonRow {
        DialogButton {
            buttonText: Translation.tr("Details")
            onClicked: {
                Quickshell.execDetached(["bash", "-c", `${Network.ethernet ? Config.options.apps.networkEthernet : Config.options.apps.network}`]);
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
