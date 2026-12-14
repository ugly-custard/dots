import qs.modules.common
import qs.modules.common.widgets
import QtQuick
import QtQuick.Layouts

RippleButton {
    id: button

    property string buttonIcon
    property string buttonText
    property real size: 120

    buttonRadius: (button.focus || button.down) ? size / 2 : Appearance.rounding.verylarge
    colBackground: button.focus ? Appearance.colors.colPrimary : Appearance.colors.colSecondaryContainer
    colBackgroundHover: colBackground
    // Hover moves focus, so the pointer and Enter always agree on one target and the label below names it.
    onHoveredChanged: if (hovered) forceActiveFocus()
    colRipple: Appearance.colors.colPrimaryActive
    property color colText: (button.down || button.focus) ?
        Appearance.m3colors.m3onPrimary : Appearance.colors.colOnLayer0

    Layout.alignment: Qt.AlignHCenter | Qt.AlignVCenter
    background.implicitHeight: size
    background.implicitWidth: size

    Behavior on buttonRadius {
        animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
    }

    Keys.onPressed: (event) => {
        if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
            // Activation can close the menu before key release reaches this persistent button.
            event.accepted = true;
            if (!event.isAutoRepeat) button.click();
        }
    }

    contentItem: MaterialSymbol {
        id: icon
        anchors.fill: parent
        color: button.colText
        horizontalAlignment: Text.AlignHCenter
        iconSize: 45
        text: buttonIcon
    }
}
