pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.services
import qs.modules.common
import qs.modules.common.widgets

/**
 * One button for the permissions KDE Connect's plugins need on the phone,
 * granted over the adb link the Android Apps page already depends on. Each
 * permission reports on its own line, with what the phone answered when it
 * refused, because Android versions differ in which of them exist.
 */
Rectangle {
    id: root

    implicitHeight: column.implicitHeight + 12 * 2
    radius: Appearance.rounding.normal
    color: Appearance.colors.colLayer2

    ColumnLayout {
        id: column
        anchors {
            left: parent.left
            right: parent.right
            top: parent.top
            margins: 12
        }
        spacing: 6

        RowLayout {
            Layout.fillWidth: true
            Layout.fillHeight: false
            spacing: 8

            MaterialSymbol {
                text: "admin_panel_settings"
                iconSize: Appearance.font.pixelSize.larger
                color: Appearance.colors.colOnLayer2
            }

            StyledText {
                Layout.fillWidth: true
                text: Translation.tr("KDE Connect permissions")
                font.pixelSize: Appearance.font.pixelSize.small
                font.weight: Font.DemiBold
                color: Appearance.colors.colOnLayer2
                elide: Text.ElideRight
            }

            DialogButton {
                buttonText: PhoneAdb.permissionsRunning ? Translation.tr("Granting…") : Translation.tr("Grant")
                confirm: true
                enabled: !PhoneAdb.permissionsRunning
                onClicked: PhoneAdb.grantPermissions()
            }
        }

        StyledText {
            Layout.fillWidth: true
            visible: PhoneAdb.permissionResults.length === 0 && PhoneAdb.permissionsError.length === 0
            text: Translation.tr("Grants notification access, contacts, file access and clipboard sync over ADB, instead of a trip through the phone's settings.")
            font.pixelSize: Appearance.font.pixelSize.smallest
            color: Appearance.colors.colSubtext
            wrapMode: Text.WordWrap
        }

        StyledText {
            Layout.fillWidth: true
            visible: PhoneAdb.permissionsError.length > 0
            text: PhoneAdb.permissionsError
            font.pixelSize: Appearance.font.pixelSize.smallest
            color: Appearance.colors.colError
            wrapMode: Text.WordWrap
        }

        Repeater {
            model: PhoneAdb.permissionResults

            delegate: RowLayout {
                id: resultRow
                required property var modelData

                Layout.fillWidth: true
                Layout.fillHeight: false
                spacing: 6

                MaterialSymbol {
                    Layout.alignment: Qt.AlignTop
                    text: resultRow.modelData.state === "ok" ? "check_circle"
                        : resultRow.modelData.state === "failed" ? "error" : "pending"
                    iconSize: Appearance.font.pixelSize.normal
                    color: resultRow.modelData.state === "failed" ? Appearance.colors.colError
                        : resultRow.modelData.state === "ok" ? Appearance.colors.colPrimary
                        : Appearance.colors.colSubtext
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 0

                    StyledText {
                        Layout.fillWidth: true
                        text: resultRow.modelData.label
                        font.pixelSize: Appearance.font.pixelSize.smaller
                        color: Appearance.colors.colOnLayer2
                        wrapMode: Text.WordWrap
                    }
                    StyledText {
                        Layout.fillWidth: true
                        // What the phone printed, so never markup.
                        textFormat: Text.PlainText
                        text: resultRow.modelData.state === "failed" ? resultRow.modelData.message : resultRow.modelData.detail
                        font.pixelSize: Appearance.font.pixelSize.smallest
                        color: resultRow.modelData.state === "failed" ? Appearance.colors.colError : Appearance.colors.colSubtext
                        wrapMode: Text.WordWrap
                    }
                }
            }
        }
    }
}
