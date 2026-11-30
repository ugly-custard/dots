import QtQuick
import QtQuick.Layouts
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions

Flow {
    id: root
    Layout.fillWidth: true
    spacing: 2

    // Segment ends follow the wrap: a button starting or ending a row gets the pill end.
    onPositioningComplete: {
        for (let i = 0; i < repeater.count; i++) {
            const item = repeater.itemAt(i), prev = repeater.itemAt(i - 1), next = repeater.itemAt(i + 1);
            if (!item) continue;
            item.leftmost = !prev || prev.y !== item.y;
            item.rightmost = !next || next.y !== item.y;
        }
    }

    property list<string> options: []
    property var currentValue: null
    property color shapeColor: Appearance.colors.colPrimaryContainer
    property color backgroundColor: Appearance.colors.colLayer1

    signal selected(var newValue)

    Repeater {
        id: repeater
        model: root.options
        delegate: GroupButton {
            id: shapeButton
            required property string modelData
            required property int index

            property bool leftmost: false
            property bool rightmost: false

            bounce: false
            toggled: root.currentValue === modelData
            leftRadius: (toggled || leftmost) ? (height / 2) : Appearance.rounding.unsharpenmore
            rightRadius: (toggled || rightmost) ? (height / 2) : Appearance.rounding.unsharpenmore
            horizontalPadding: 12
            verticalPadding: 8
            colBackground: Appearance.colors.colSecondaryContainer
            colBackgroundHover: Appearance.colors.colSecondaryContainerHover
            colBackgroundActive: Appearance.colors.colSecondaryContainerActive

            contentItem: MaterialShape {
                implicitSize: Appearance.font.pixelSize.larger
                shape: ShapeUtils.getShape(shapeButton.modelData)
                color: shapeButton.toggled
                    ? Appearance.colors.colOnPrimary
                    : root.shapeColor
                Behavior on color {
                    ColorAnimation { duration: 180 }
                }
            }

            onClicked: root.selected(shapeButton.modelData)
        }
    }
}