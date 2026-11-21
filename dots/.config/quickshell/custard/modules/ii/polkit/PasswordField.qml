import QtQuick
import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.widgets
import qs.modules.ii.lock

/**
 * The lock screen's masked field: a `ToolbarTextField` whose characters are
 * drawn as `PasswordChars`' Material shapes, so the polkit prompt shows the same
 * glyphs as the lock screen rather than plain bullets.
 *
 * The overlay is `enabled: false` because `PasswordChars` is a `Flickable` drawn
 * over the field: without it the click that should focus the field is eaten.
 */
ToolbarTextField {
    id: root

    // A polkit flow may ask for a visible response (`flow.responseVisible`).
    property bool masked: true
    // Still needed while the shapes show: turning the switch off falls back to it.
    property color colText: Appearance.colors.colOnLayer1
    property int charSize: 20
    property bool materialShapeChars: false

    echoMode: root.masked ? TextInput.Password : TextInput.Normal
    inputMethodHints: root.masked ? Qt.ImhSensitiveData : Qt.ImhNone
    clip: true

    // Transparent rather than hidden: the field still holds the text, cursor and
    // selection; the shapes are a picture of it.
    color: ColorUtils.transparentize(root.colText, root.materialShapeChars ? 1 : 0)
    selectedTextColor: root.materialShapeChars ? "transparent" : Appearance.colors.colOnSecondaryContainer
    selectionColor: root.materialShapeChars ? "transparent" : Appearance.colors.colSecondaryContainer

    Loader {
        active: root.materialShapeChars
        enabled: false
        anchors {
            fill: parent
            leftMargin: root.padding
            rightMargin: root.padding
        }
        sourceComponent: PasswordChars {
            charSize: root.charSize
            length: root.text.length
            selectionStart: root.selectionStart
            selectionEnd: root.selectionEnd
            cursorPosition: root.cursorPosition
            showCursor: root.activeFocus
        }
    }
}
