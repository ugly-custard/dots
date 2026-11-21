import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.widgets

// Sits inside the card's padding like every other row: bleeding out of it put
// the confirm button's edge past the field above and left the bottom padding short.
RowLayout {
    id: root
    // M3's 8dp: once Cancel is outlined, the row's spacing is the only gap
    // between two edged containers.
    spacing: 8

    // The row is the smallest thing that sees every action; DialogButton reads
    // this to decide whether it is the outlined half of the pair.
    readonly property bool hasFilledAction: {
        for (const child of root.children)
            if (child.dialogActionFilled === true)
                return true;
        return false;
    }
}
