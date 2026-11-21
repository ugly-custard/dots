import qs.modules.common
import QtQuick

/**
 * A standalone pill in the bar (ImI's, used by the record indicator): a pill
 * on the group pill's centre line that fades and scales with `shown` and dims
 * while hovered, sized to the content declared inside it (a RowLayout
 * across, a ColumnLayout when the bar is vertical).
 */
Rectangle {
    id: pill

    property bool vertical: false
    property bool shown: true
    // Dims to say "this is pressable" while the widget's pointer area is over it.
    property bool dimmed: false
    default property alias content: slot.data

    anchors.centerIn: parent
    radius: Appearance.rounding.full
    // Fade + scale with the show/hide so it eases in and out.
    opacity: pill.shown ? (pill.dimmed ? 0.88 : 1) : 0
    scale: pill.shown ? 1 : 0.7
    transformOrigin: Item.Center
    Behavior on opacity {
        animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
    }
    Behavior on scale {
        animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
    }
    implicitWidth: slot.implicitWidth + (pill.vertical ? 4 : 12) * 2
    // A badge inside the group pill, not a group pill of its own: BarGroup's
    // pill is 32 tall (its 4px insets off the 40px bar), and the badge sits
    // 2px inside it.
    implicitHeight: pill.vertical
        ? slot.implicitHeight + 4 * 2
        : 28

    // Sized from the VISIBLE content: a widget declares a row for the
    // horizontal bar and a column for the vertical one and hides the other,
    // and childrenRect counts a hidden child (measured: a 120px hidden row
    // widened a 30px vertical pill to 142).
    Item {
        id: slot
        anchors.centerIn: parent
        implicitWidth: {
            let w = 0;
            for (let i = 0; i < slot.children.length; i++) {
                const c = slot.children[i];
                if (c.visible) w = Math.max(w, c.implicitWidth);
            }
            return w;
        }
        implicitHeight: {
            let h = 0;
            for (let i = 0; i < slot.children.length; i++) {
                const c = slot.children[i];
                if (c.visible) h = Math.max(h, c.implicitHeight);
            }
            return h;
        }
    }
}
