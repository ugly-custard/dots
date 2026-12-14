import QtQuick
import qs.modules.common
import qs.modules.common.widgets
import qs.services

QuickToggleButton {
    id: root
    visible: ProtonVpn.available
    toggled: ProtonVpn.connected
    buttonIcon: ProtonVpn.materialSymbol
    onClicked: ProtonVpn.toggle()

    StyledToolTip {
        text: ProtonVpn.transitioning
            ? Translation.tr("Proton VPN | %1…").arg(ProtonVpn.state)
            : ProtonVpn.connected
                ? Translation.tr("Proton VPN | %1 · click to disconnect").arg(ProtonVpn.server)
                : Translation.tr("Proton VPN | Click to connect to the fastest server")
    }
}
