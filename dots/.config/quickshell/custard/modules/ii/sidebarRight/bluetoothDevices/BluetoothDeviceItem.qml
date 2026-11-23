import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.widgets
import qs.services
import QtQuick
import QtQuick.Layouts

DialogListItem {
    id: root
    required property var device
    property bool expanded: false
    pointingHandCursor: !expanded
    active: BluetoothStatus.isConnected(root.device)
    // Unlike a network row, a connected device row still opens its actions.
    colBackgroundHover: active ? Appearance.colors.colPrimaryContainerHover : Appearance.colors.colLayer4Hover

    onClicked: expanded = !expanded
    altAction: () => expanded = !expanded

    contentItem: ColumnLayout {
        anchors {
            fill: parent
            topMargin: root.verticalPadding
            leftMargin: root.horizontalPadding
            rightMargin: root.horizontalPadding
        }
        spacing: 0

        RowLayout {
            // Name
            spacing: 12

            MaterialSymbol {
                iconSize: Appearance.font.pixelSize.huge
                text: Icons.getBluetoothDeviceMaterialSymbol(root.device?.icon || "")
                color: root.colText
            }

            ColumnLayout {
                spacing: 2
                Layout.fillWidth: true
                // The device name is an identity the user cannot look up
                // elsewhere; the status line below is ours and stays elided.
                MarqueeText {
                    Layout.fillWidth: true
                    color: root.colText
                    text: root.device?.name || Translation.tr("Unknown device")
                }
                StyledText {
                    visible: (BluetoothStatus.isConnected(root.device) || root.device?.paired) ?? false
                    Layout.fillWidth: true
                    font.pixelSize: Appearance.font.pixelSize.smaller
                    color: root.colSubtext
                    elide: Text.ElideRight
                    text: {
                        if (!root.device?.paired) return "";
                        let statusText = BluetoothStatus.isConnected(root.device) ? Translation.tr("Connected") : Translation.tr("Paired");
                        if (!root.device?.batteryAvailable) return statusText;
                        statusText += ` • ${Math.round(root.device?.battery * 100)}%`;
                        return statusText;
                    }
                }
            }

            MaterialSymbol {
                text: "keyboard_arrow_down"
                iconSize: Appearance.font.pixelSize.larger
                color: root.colSubtext
                rotation: root.expanded ? 180 : 0
                Behavior on rotation {
                    animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
                }
            }
        }

        WindowDialogButtonRow {
            visible: root.expanded
            Layout.topMargin: 8
            Item {
                Layout.fillWidth: true
            }
            DialogButton {
                readonly property bool p: root.device?.paired ?? false
                colBackground: p ? Appearance.colors.colError : ColorUtils.transparentize(Appearance.colors.colLayer3, 1)
                colBackgroundHover: p ? Appearance.colors.colErrorHover : ColorUtils.transparentize(Appearance.colors.colLayer3, 1)
                colRipple: p ? Appearance.colors.colErrorActive : Appearance.colors.colLayer3Hover
                colText: p ? Appearance.colors.colOnError : Appearance.colors.colPrimary

                buttonText: p ? Translation.tr("Forget") : Translation.tr("Always connect")
                onClicked: {
                    const device = root.device;
                    if (!device) return;
                    if (device.paired) {
                        device.forget();
                    } else {
                        device.pair();
                    }
                }
            }
            DialogButton {
                confirm: true
                buttonText: BluetoothStatus.isConnected(root.device) ? Translation.tr("Disconnect") : Translation.tr("Connect")

                onClicked: {
                    const device = root.device;
                    if (!device) return;
                    // Disconnect() works even in the state where BlueZ reports the
                    // device as disconnected (see BluetoothStatus.isConnected).
                    if (BluetoothStatus.isConnected(device)) {
                        device.disconnect();
                    } else {
                        device.connect();
                    }
                }
            }
        }
        Item {
            Layout.fillHeight: true
        }
    }
}
