import qs.modules.common
import qs.modules.common.widgets
import qs.services
import QtQuick
import QtQuick.Layouts

DialogListItem {
    id: root
    required property var profile
    property bool confirmingDelete: false

    readonly property bool isActive: Vpn.activeUuids.includes(profile.uuid)
    signal connectRequested()

    active: isActive
    enabled: !Vpn.busy
    onClicked: if (!confirmingDelete) { if (!isActive) root.connectRequested(); Vpn.connectTo(profile.uuid); }

    contentItem: RowLayout {
        anchors {
            fill: parent
            topMargin: root.verticalPadding
            bottomMargin: root.verticalPadding
            leftMargin: root.horizontalPadding
            rightMargin: root.horizontalPadding
        }
        spacing: 12

        MaterialSymbol {
            text: "vpn_key"
            iconSize: Appearance.font.pixelSize.huge
            color: root.colText
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 0

            StyledText {
                Layout.fillWidth: true
                text: root.profile.name
                elide: Text.ElideRight
                textFormat: Text.PlainText
                color: root.colText
            }
            StyledText {
                text: (root.profile.type === "wireguard" ? "WireGuard" : "OpenVPN") + (root.isActive ? " • " + Translation.tr("Connected") : "")
                font.pixelSize: Appearance.font.pixelSize.smaller
                color: root.colSubtext
            }
        }

        MaterialSymbol {
            visible: root.isActive && !root.confirmingDelete
            text: "check"
            iconSize: Appearance.font.pixelSize.larger
            color: root.colSubtext
        }

        DialogButton {
            visible: root.confirmingDelete
            buttonText: Translation.tr("Delete?")
            colText: Appearance.m3colors.m3error
            onClicked: {
                root.confirmingDelete = false;
                const uuid = root.profile.uuid;
                Qt.callLater(() => Vpn.remove(uuid));
            }
        }
        DialogButton {
            visible: root.confirmingDelete
            buttonText: Translation.tr("Cancel")
            onClicked: root.confirmingDelete = false
        }
        RippleButton {
            visible: !root.confirmingDelete
            implicitWidth: 32
            implicitHeight: 32
            buttonRadius: 16
            colBackground: "transparent"
            onClicked: root.confirmingDelete = true
            contentItem: Item {
                MaterialSymbol {
                    anchors.centerIn: parent
                    text: "delete"
                    iconSize: 18
                    color: root.colSubtext
                }
            }
        }
    }
}
