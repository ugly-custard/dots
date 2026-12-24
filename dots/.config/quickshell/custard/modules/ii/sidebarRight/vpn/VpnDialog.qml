import qs
import qs.services
import qs.modules.ii.sidebarRight.tailscale
import qs.modules.common
import qs.modules.common.widgets
import QtQuick
import QtQuick.Layouts
import Quickshell

WindowDialog {
    id: root
    // Match Night Light's fixed card; the body scrolls instead of growing.
    backgroundHeight: 700

    readonly property bool anyBusy: ProtonVpn.transitioning || CloudflareWarp.busy || Vpn.busy || Tailscale.commandPending

    // Tailscale itself can coexist with another VPN; only its exit node
    // competes for the default route, so clear that instead of taking it down.
    function yieldDefaultRoute(except) {
        if (except !== "proton" && ProtonVpn.connected) ProtonVpn.disconnect();
        if (except !== "warp" && CloudflareWarp.connected) CloudflareWarp.disconnect();
        if (except !== "profile" && Vpn.connected) Vpn.toggle();
        if (except !== "tailscale" && Tailscale.exitNodeActive) Tailscale.clearExitNode();
    }

    WindowDialogTitle {
        text: Translation.tr("VPN")
    }
    WindowDialogSeparator {
        visible: !root.anyBusy
    }
    StyledIndeterminateProgressBar {
        visible: root.anyBusy
        Layout.fillWidth: true
    }
    StyledFlickable {
        id: body
        Layout.fillWidth: true
        Layout.fillHeight: true
        contentHeight: sections.implicitHeight
        clip: true

        ColumnLayout {
            id: sections
            width: body.width
            spacing: 10

    WindowDialogSectionHeader {
        text: Translation.tr("Proton VPN")
        visible: ProtonVpn.available
        Layout.bottomMargin: -6
    }

    GroupedList {
        visible: ProtonVpn.available
        itemVerticalPadding: 16
        bgcolor: Appearance.colors.colLayer4
        bigRadius: Appearance.rounding.small

        ConfigSwitch {
            Layout.topMargin: -2
            iconSize: Appearance.font.pixelSize.larger
            buttonIcon: "check"
            text: ProtonVpn.transitioning
                ? Translation.tr("%1…").arg(ProtonVpn.state)
                : ProtonVpn.connected
                    ? Translation.tr("Connected · %1").arg(ProtonVpn.server || ProtonVpn.country)
                    : Translation.tr("Connect to fastest server")
            checked: ProtonVpn.connected
            enabled: !root.anyBusy
            onClicked: {
                if (!checked) root.yieldDefaultRoute("proton");
                ProtonVpn.toggle();
            }
        }
    }

    WindowDialogSectionHeader {
        text: Translation.tr("Cloudflare WARP")
        visible: CloudflareWarp.installed
        Layout.bottomMargin: -6
    }

    GroupedList {
        visible: CloudflareWarp.installed
        itemVerticalPadding: 16
        bgcolor: Appearance.colors.colLayer4
        bigRadius: Appearance.rounding.small

        ConfigSwitch {
            Layout.topMargin: -2
            iconSize: Appearance.font.pixelSize.larger
            buttonIcon: "check"
            text: !CloudflareWarp.daemonUp
                ? Translation.tr("Daemon not running (warp-svc)")
                : CloudflareWarp.connected
                    ? Translation.tr("Connected")
                    : Translation.tr("Disconnected")
            checked: CloudflareWarp.connected
            enabled: CloudflareWarp.daemonUp && !root.anyBusy
            onClicked: {
                if (!checked) root.yieldDefaultRoute("warp");
                CloudflareWarp.toggle();
            }
        }
    }

    WindowDialogSectionHeader {
        text: Translation.tr("Saved VPNs")
        Layout.bottomMargin: -6
    }

    Column {
        Layout.fillWidth: true
        spacing: 0

        Repeater {
            model: ScriptModel {
                values: Vpn.profiles
            }
            delegate: VpnProfileItem {
                required property var modelData
                profile: modelData
                width: parent.width
                height: 48
                enabled: !root.anyBusy
                onConnectRequested: root.yieldDefaultRoute("profile")
            }
        }

        // PagePlaceholder fills its parent, so the parent has to provide the height.
        Item {
            visible: Vpn.profiles.length === 0
            width: parent.width
            height: 160

            PagePlaceholder {
                icon: "vpn_key_off"
                title: Translation.tr("No saved VPNs yet")
                description: Translation.tr("Import a WireGuard or OpenVPN file")
                descriptionHorizontalAlignment: Text.AlignHCenter
                shape: MaterialShape.Shape.Cookie7Sided
            }
        }
    }

    WindowDialogSectionHeader {
        text: Translation.tr("Tailscale")
        visible: Tailscale.installed
        Layout.bottomMargin: -6
    }

    GroupedList {
        visible: Tailscale.installed
        itemVerticalPadding: 16
        bgcolor: Appearance.colors.colLayer4
        bigRadius: Appearance.rounding.small

        ConfigSwitch {
            Layout.topMargin: -2
            iconSize: Appearance.font.pixelSize.larger
            buttonIcon: "check"
            text: !Tailscale.available
                ? Translation.tr("Daemon not running")
                : Tailscale.running
                    ? Translation.tr("Connected")
                    : Translation.tr("Disconnected")
            checked: Tailscale.running
            enabled: Tailscale.available && !root.anyBusy
            onClicked: Tailscale.toggle()
        }
    }

    WindowDialogSectionHeader {
        text: Translation.tr("Exit node")
        visible: Tailscale.installed && Tailscale.running
        Layout.bottomMargin: -6
    }

    Column {
        visible: Tailscale.installed && Tailscale.running
        Layout.fillWidth: true
        spacing: 4

        TailscaleExitNodeItem {
            exitNode: null
            active: !Tailscale.exitNodeActive
            width: parent.width
            enabled: !root.anyBusy
            onPicked: Tailscale.clearExitNode()
        }

        Repeater {
            model: ScriptModel {
                values: Tailscale.exitNodes
            }
            delegate: TailscaleExitNodeItem {
                required property var modelData
                exitNode: modelData
            active: modelData.active === true
            width: parent.width
            enabled: !root.anyBusy
            onPicked: node => {
                root.yieldDefaultRoute("tailscale");
                Tailscale.setExitNode(node.ip);
            }
            }
        }
    }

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
