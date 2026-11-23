import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import QtQuick
import QtQuick.Layouts
import Quickshell

WindowDialog {
    id: root
    backgroundHeight: Vpn.profiles.length === 0 ? 330 : 480

    WindowDialogTitle {
        text: Translation.tr("VPN")
    }
    WindowDialogSeparator {
        visible: !Vpn.busy
    }
    StyledIndeterminateProgressBar {
        visible: Vpn.busy
        Layout.fillWidth: true
    }

    ListView {
        id: profilesView
        Layout.fillHeight: true
        Layout.fillWidth: true

        clip: true
        spacing: 4

        model: ScriptModel {
            values: Vpn.profiles
        }

        TouchpadScrollArea { flickable: profilesView }

        delegate: VpnProfileItem {
            required property var modelData
            profile: modelData
            width: ListView.view.width
        }

        PagePlaceholder {
            shown: Vpn.profiles.length === 0
            icon: "vpn_key_off"
            title: Translation.tr("No VPN profiles yet")
            description: Translation.tr("Import a WireGuard or OpenVPN file")
            descriptionHorizontalAlignment: Text.AlignHCenter
            shape: MaterialShape.Shape.Cookie7Sided
        }
    }

    WindowDialogSeparator {}
    WindowDialogButtonRow {
        DialogButton {
            buttonText: Translation.tr("Import")
            onClicked: Vpn.pickAndImport()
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
