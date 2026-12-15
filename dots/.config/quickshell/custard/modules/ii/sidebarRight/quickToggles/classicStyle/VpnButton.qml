import QtQuick
import qs.modules.common
import qs.modules.common.widgets
import qs.services

QuickToggleButton {
    id: root
    signal openMenu()

    // A saved VPN outranks direct Tailscale: the tile tracks the default route.
    readonly property string activeProvider: ProtonVpn.connected ? "proton"
        : CloudflareWarp.connected ? "warp"
        : Vpn.connected ? "profile"
        : Tailscale.running ? "tailscale" : ""

    toggled: activeProvider !== ""
    buttonIcon: "vpn_key"
    onClicked: {
        if (activeProvider === "proton") ProtonVpn.disconnect();
        else if (activeProvider === "warp") CloudflareWarp.disconnect();
        else if (activeProvider === "profile") Vpn.toggle();
        else if (activeProvider === "tailscale") Tailscale.toggle();
        else if (ProtonVpn.available) ProtonVpn.connect();
        else if (CloudflareWarp.available) CloudflareWarp.toggle();
        else if (Tailscale.installed) Tailscale.toggle();
        else Vpn.toggle();
    }
    altAction: () => root.openMenu()

    StyledToolTip {
        text: activeProvider === "proton"
            ? Translation.tr("Proton VPN | %1 · click to disconnect, right-click for providers").arg(ProtonVpn.server)
            : activeProvider === "warp" ? Translation.tr("Cloudflare WARP | Click to disconnect, right-click for providers")
            : activeProvider === "profile" ? Translation.tr("%1 | Click to disconnect, right-click for providers").arg(Vpn.activeProfile?.name ?? "VPN")
            : activeProvider === "tailscale" ? Translation.tr("Tailscale | Click to disconnect, right-click for providers")
            : Translation.tr("VPN | Click to connect, right-click for providers")
    }
}
