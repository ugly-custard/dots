import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.widgets
import QtQuick

// A tonal tile, one tier above the dialog card, as the sidebar's toggles sit
// one tier above their panel. `active` (connected, selected) takes the primary
// container, the sidebar's "on" colour.
RippleButton {
    id: root
    property bool active: false
    // For the row's content, so text and icons follow the tile's tone.
    readonly property color colText: active ? Appearance.colors.colOnPrimaryContainer : Appearance.colors.colOnLayer4
    // onSurfaceVariant, not outline: outline is under 4.5:1 on colLayer4.
    readonly property color colSubtext: active ? Appearance.colors.colOnPrimaryContainer : Appearance.colors.colOnSurfaceVariant

    horizontalPadding: 12
    verticalPadding: 10

    clip: true
    pointingHandCursor: !active    
    implicitWidth: contentItem.implicitWidth + horizontalPadding * 2
    implicitHeight: contentItem.implicitHeight + verticalPadding * 2
    Behavior on implicitHeight {
        animation: Appearance.animation.elementMove.numberAnimation.createObject(this)
    }

    colBackground: active ? Appearance.colors.colPrimaryContainer : Appearance.colors.colLayer4
    colBackgroundHover: active ? colBackground : Appearance.colors.colLayer4Hover
    colRipple: active ? Appearance.colors.colPrimaryContainerActive : Appearance.colors.colLayer4Active
    buttonRadius: Appearance.rounding.small
}
