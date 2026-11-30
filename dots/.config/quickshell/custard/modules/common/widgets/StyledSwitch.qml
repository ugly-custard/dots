import qs.modules.common
import QtQuick
import QtQuick.Controls
import QtQuick.Effects

Switch {
    id: root
    property real scale: 0.75
    implicitHeight: 30 * root.scale
    implicitWidth: 52 * root.scale

    property color activeColor: Appearance.colors.colPrimary
    property color inactiveColor: Appearance.colors.colSurfaceContainerHighest

    PointingHandInteraction {}

    background: Rectangle {
        width: parent.width
        height: parent.height
        radius: Appearance.rounding.full
        color: root.checked ? root.activeColor : root.inactiveColor
        // M3: the off track is outlined so it reads against any surface.
        border.width: root.checked ? 0 : 2
        border.color: Appearance.colors.colOutline

        Behavior on color {
            animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this)
        }
    }

    indicator: Rectangle {
        // M3: the off thumb is smaller, so state reads from shape as well as colour.
        readonly property real thumbSize: (root.checked ? 26 : 16) * root.scale
        readonly property real pad: (root.height - thumbSize) / 2
        readonly property real stretchExtra: 4 * root.scale

        width: (root.pressed || root.down)
            ? thumbSize + stretchExtra
            : thumbSize
        height: thumbSize
        radius: Appearance.rounding.full

        color: root.checked ? Appearance.colors.colOnPrimary : Appearance.colors.colOutline
        Behavior on color {
            animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this)
        }

        layer.enabled: root.checked
        layer.effect: MultiEffect {
            shadowEnabled: true
            shadowColor: Appearance.colors.colShadow
            shadowVerticalOffset: 1
            shadowHorizontalOffset: 0
            shadowBlur: 0.4
        }

        anchors.verticalCenter: parent.verticalCenter
        anchors.left: parent.left
        anchors.leftMargin: root.checked
            ? ((root.pressed || root.down)
                ? parent.width - width - pad - stretchExtra
                : parent.width - width - pad)
            : pad

        Behavior on anchors.leftMargin {
            animation: Appearance.animation.elementMoveSmall.numberAnimation.createObject(this)
        }
        Behavior on width {
            animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
        }
        Behavior on height {
            animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
        }
    }
}
