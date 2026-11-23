import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.widgets
import QtQuick

/**
 * Material 3 dialog button. See https://m3.material.io/components/dialogs/overview
 */
RippleButton {
    id: root

    property string buttonText
    // The action the dialog is asking for. One flag rather than four colours at
    // every call site, so every dialog's confirm is the same filled pill.
    property bool confirm: false
    padding: 16
    implicitHeight: 36
    implicitWidth: buttonTextWidget.implicitWidth + padding * 2
    buttonRadius: Appearance?.rounding.full ?? 9999

    property color colEnabled: root.confirm ? Appearance.colors.colOnPrimary : Appearance.colors.colPrimary
    property color colDisabled: Appearance?.m3colors.m3outline ?? "#8D8C96"
    colBackground: root.confirm ? Appearance.colors.colPrimary : ColorUtils.transparentize(Appearance.colors.colLayer3)
    colBackgroundHover: root.confirm ? Appearance.colors.colPrimaryHover : Appearance.colors.colLayer3Hover
    colRipple: root.confirm ? Appearance.colors.colPrimaryActive : Appearance.colors.colLayer3Active
    property alias colText: buttonTextWidget.color

    // Read off `colBackground`, not `buttonColor`: the latter is transparentized
    // while disabled, so a filled confirm would stop counting as one while it
    // waits on the response it submitted. Not named `filled` because
    // `ConfigTextArea` already declares one and the row asks children duck-typed.
    readonly property bool dialogActionFilled: root.colBackground.a > 0

    // Beside a filled confirm the dismissing action is outlined: two flat
    // buttons don't say which one the dialog is asking for, and a bare label
    // next to a container reads as a link. Derived from the row so a dialog
    // that grows a filled confirm needs nothing else; outside a
    // WindowDialogButtonRow this reads `undefined` and stays flat.
    property bool outlined: !root.dialogActionFilled && (parent?.hasFilledAction ?? false)
    border: root.outlined
    // `colOutline`, not RippleButton's `colOutlineVariant`: the variant is a
    // subtle boundary, and subtle is what failed here.
    colBorder: Appearance.colors.colOutline

    contentItem: StyledText {
        id: buttonTextWidget
        anchors.fill: parent
        anchors.leftMargin: root.padding
        anchors.rightMargin: root.padding
        text: buttonText
        horizontalAlignment: Text.AlignHCenter
        font.pixelSize: Appearance?.font.pixelSize.small ?? 12
        color: root.enabled ? root.colEnabled : root.colDisabled

        Behavior on color {
            animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this)
        }
    }

}
