import QtQuick
import qs.services
import qs.modules.common

QuickToggleModel {
    // A saved VPN outranks direct Tailscale: the tile tracks the default route.
    readonly property string activeProvider: ProtonVpn.connected ? "proton"
        : CloudflareWarp.connected ? "warp"
        : Vpn.connected ? "profile"
        : Tailscale.running ? "tailscale" : ""

    name: Translation.tr("VPN")
    icon: "vpn_key"
    statusText: ProtonVpn.transitioning || Vpn.busy || CloudflareWarp.busy || Tailscale.commandPending
        ? Translation.tr("Working…")
        : activeProvider === "proton" ? (ProtonVpn.server || Translation.tr("Proton VPN"))
        : activeProvider === "warp" ? Translation.tr("Cloudflare WARP")
        : activeProvider === "tailscale" ? (Tailscale.exitNodeActive ? Tailscale.currentExitNodeName : Translation.tr("Tailscale"))
        : activeProvider === "profile" ? Vpn.activeProfile?.name ?? ""
        : ProtonVpn.available ? Translation.tr("Proton VPN · off")
        : Vpn.available ? (Vpn.selectedProfile?.name ?? Translation.tr("Set up"))
        : Translation.tr("Set up")
    tooltipText: Translation.tr("VPN | Right-click to manage providers")

    toggled: activeProvider !== ""
    mainAction: () => {
        if (activeProvider === "proton") ProtonVpn.disconnect();
        else if (activeProvider === "warp") CloudflareWarp.disconnect();
        else if (activeProvider === "profile") Vpn.toggle();
        else if (activeProvider === "tailscale") Tailscale.toggle();
        else if (ProtonVpn.available) ProtonVpn.connect();
        else if (CloudflareWarp.available) CloudflareWarp.toggle();
        else if (Tailscale.installed) Tailscale.toggle();
        else Vpn.toggle();
    }
    hasMenu: true
}
